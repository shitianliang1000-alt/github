"""Copies, moves and removes whole files and folders."""

import errno as _errno
import os
import stat as _stat
import _os

COPY_BUFSIZE = 262144


class Error(OSError):
    pass


class SameFileError(Error):
    """Raised when a file would be copied to itself."""


class SpecialFileError(OSError):
    """Raised when something that is no usual file would be copied."""


class ExecError(OSError):
    """Raised when a program could not be started."""


class ReadError(OSError):
    """Raised when an archive cannot be read."""


class RegistryError(Exception):
    """Raised when a kind of archives is not known."""


def copyfileobj(fsrc, fdst, length=0):
    """Copies what is still to be read in one open file to another."""
    if not length:
        length = COPY_BUFSIZE
    while True:
        part = fsrc.read(length)
        if not part:
            break
        fdst.write(part)


def _same(src, dst):
    try:
        return os.path.samefile(src, dst)
    except OSError:
        return False


def _check_kind(path):
    try:
        mode = os.stat(path).st_mode
    except OSError:
        return
    if _stat.S_ISFIFO(mode):
        name = path.path if isinstance(path, os.DirEntry) else path
        raise SpecialFileError("`" + str(name) + "` is a named pipe")


def copyfile(src, dst, *, follow_symlinks=True):
    """Copies what is in a file, and nothing else."""
    if _same(src, dst):
        raise SameFileError(repr(src) + " and " + repr(dst) +
                            " are the same file")
    _check_kind(src)
    _check_kind(dst)
    if not follow_symlinks and os.path.islink(src):
        os.symlink(os.readlink(src), dst)
        return dst
    source = os.open(src, os.O_RDONLY | os.O_CLOEXEC)
    try:
        if _stat.S_ISDIR(os.fstat(source).st_mode):
            raise IsADirectoryError(_errno.EISDIR, "Is a directory", src)
        target = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_TRUNC |
                         os.O_CLOEXEC, 0o666)
        try:
            while True:
                part = _os.read(source, COPY_BUFSIZE)
                if not part:
                    break
                done = _os.write(target, part)
                while done < len(part):
                    part = part[done:]
                    done = _os.write(target, part)
        finally:
            os.close(target)
    finally:
        os.close(source)
    return dst


def copymode(src, dst, *, follow_symlinks=True):
    """Copies who may read and write a file."""
    if not follow_symlinks and os.path.islink(src) and os.path.islink(dst):
        return
    os.chmod(dst, _stat.S_IMODE(os.stat(src).st_mode))


def copystat(src, dst, *, follow_symlinks=True):
    """Copies who may read and write a file, and its times."""
    if not follow_symlinks and os.path.islink(src) and os.path.islink(dst):
        st = os.stat(src, follow_symlinks=False)
        os.utime(dst, ns=(st.st_atime_ns, st.st_mtime_ns),
                 follow_symlinks=False)
        return
    st = os.stat(src)
    os.utime(dst, ns=(st.st_atime_ns, st.st_mtime_ns))
    os.chmod(dst, _stat.S_IMODE(st.st_mode))


def _target(src, dst):
    if os.path.isdir(dst):
        return os.path.join(dst, os.path.basename(src))
    return dst


def copy(src, dst, *, follow_symlinks=True):
    """Copies a file, to a name or into a folder."""
    dst = _target(src, dst)
    copyfile(src, dst, follow_symlinks=follow_symlinks)
    copymode(src, dst, follow_symlinks=follow_symlinks)
    return dst


def copy2(src, dst, *, follow_symlinks=True):
    """Copies a file with its times."""
    dst = _target(src, dst)
    copyfile(src, dst, follow_symlinks=follow_symlinks)
    copystat(src, dst, follow_symlinks=follow_symlinks)
    return dst


def ignore_patterns(*patterns):
    """For copytree: leaves out names that fit one of the patterns."""
    def _ignore_patterns(path, names):
        import fnmatch
        found = set()
        for pattern in patterns:
            found.update(fnmatch.filter(names, pattern))
        return found
    return _ignore_patterns


def copytree(src, dst, symlinks=False, ignore=None, copy_function=copy2,
             ignore_dangling_symlinks=False, dirs_exist_ok=False):
    """Copies a folder with everything in it."""
    names = os.listdir(src)
    left_out = ignore(os.fspath(src), list(names)) if ignore else ()
    os.makedirs(dst, exist_ok=dirs_exist_ok)
    errors = []
    for name in names:
        if name in left_out:
            continue
        source = os.path.join(src, name)
        target = os.path.join(dst, name)
        try:
            if os.path.islink(source):
                goal = os.readlink(source)
                if symlinks:
                    os.symlink(goal, target)
                    copystat(source, target, follow_symlinks=False)
                    continue
                if not os.path.exists(source) and ignore_dangling_symlinks:
                    continue
            if os.path.isdir(source):
                copytree(source, target, symlinks, ignore, copy_function,
                         ignore_dangling_symlinks, dirs_exist_ok)
            else:
                copy_function(source, target)
        except Error as e:
            errors.extend(e.args[0])
        except OSError as e:
            errors.append((source, target, str(e)))
    try:
        copystat(src, dst)
    except OSError as e:
        errors.append((src, dst, str(e)))
    if errors:
        raise Error(errors)
    return dst


def _remove_tree(path, failed):
    try:
        names = _os.names_in("scandir", path, False)
    except FileNotFoundError:
        return
    except OSError as e:
        e.filename = path
        failed(os.scandir, path, e)
        names = ()
    for name in names:
        full = os.path.join(path, name)
        if os.path.isdir(full) and not os.path.islink(full):
            _remove_tree(full, failed)
        else:
            try:
                os.unlink(full)
            except FileNotFoundError:
                pass
            except OSError as e:
                failed(os.unlink, full, e)
    try:
        os.rmdir(path)
    except FileNotFoundError:
        pass
    except OSError as e:
        failed(os.rmdir, path, e)


def rmtree(path, ignore_errors=False, onerror=None, *, onexc=None,
           dir_fd=None):
    """Removes a folder and everything in it."""
    if dir_fd is not None:
        raise NotImplementedError("Osumium does not have dir_fd")
    if ignore_errors:
        def failed(function, name, e):
            pass
    elif onexc is not None:
        failed = onexc
    elif onerror is not None:
        def failed(function, name, e):
            onerror(function, name, (type(e), e, e.__traceback__))
    else:
        def failed(function, name, e):
            raise e
    if isinstance(path, bytes):
        path = os.fsdecode(path)
    try:
        os.lstat(path)
    except OSError as e:
        failed(os.lstat, path, e)
        return
    if os.path.islink(path):
        e = OSError("Cannot call rmtree on a symbolic link")
        e.filename = path
        failed(os.path.islink, path, e)
        return
    _remove_tree(path, failed)


rmtree.avoids_symlink_attacks = False


def _is_inside(src, dst):
    src = os.path.abspath(src)
    dst = os.path.abspath(dst)
    if not src.endswith(os.path.sep):
        src += os.path.sep
    if not dst.endswith(os.path.sep):
        dst += os.path.sep
    return dst.startswith(src)


def move(src, dst, copy_function=copy2):
    """Moves a file or a folder, to a name or into a folder."""
    target = dst
    if os.path.isdir(dst):
        if _same(src, dst) and not os.path.islink(src):
            os.rename(src, dst)
            return
        target = os.path.join(dst, os.path.basename(
            os.fspath(src).rstrip("/" + (os.altsep and os.sep or ""))))
        if os.path.exists(target):
            raise Error("Destination path '" + target + "' already exists")
    try:
        os.rename(src, target)
    except OSError:
        if os.path.islink(src):
            os.symlink(os.readlink(src), target)
            os.unlink(src)
        elif os.path.isdir(src):
            if _is_inside(src, dst):
                raise Error("Cannot move a directory '" + str(src) +
                            "' into itself '" + str(dst) + "'.")
            copytree(src, target, copy_function=copy_function, symlinks=True)
            rmtree(src)
        else:
            copy_function(src, target)
            os.unlink(src)
    return target


class _Usage(os._Record):
    __c_name__ = "shutil.usage"
    __slots__ = ()
    _fields = ("total", "used", "free")
    total = property(lambda self: self[0])
    used = property(lambda self: self[1])
    free = property(lambda self: self[2])


def disk_usage(path):
    """How many bytes the disk has in all, are used, and are free."""
    st = os.statvfs(path)
    return _Usage((st.f_blocks * st.f_frsize,
                   (st.f_blocks - st.f_bfree) * st.f_frsize,
                   st.f_bavail * st.f_frsize))


def chown(path, user=None, group=None, *, dir_fd=None, follow_symlinks=True):
    raise NotImplementedError("Osumium does not change the owner of files")


def which(cmd, mode=os.F_OK | os.X_OK, path=None):
    """Where the program is that a command starts, or None."""
    def fits(name):
        return (os.path.exists(name) and os.access(name, mode) and
                not os.path.isdir(name))

    if os.path.dirname(cmd):
        if os.name != "nt":
            return cmd if fits(cmd) else None
        folders = [""]
    else:
        if path is None:
            path = os.environ.get("PATH")
            if path is None:
                path = os.defpath
        if not path:
            return None
        path = os.fspath(path)
        if isinstance(path, bytes):
            path = os.fsdecode(path)
        folders = path.split(os.pathsep)
        if os.name == "nt":
            folders.insert(0, os.curdir)
    names = [cmd]
    if os.name == "nt":
        ends = os.environ.get("PATHEXT", ".COM;.EXE;.BAT;.CMD").split(";")
        if not any(cmd.lower().endswith(x.lower()) for x in ends if x):
            names = [cmd + x for x in ends if x] + [cmd]
    seen = set()
    for folder in folders:
        key = os.path.normcase(folder)
        if key in seen:
            continue
        seen.add(key)
        for name in names:
            full = os.path.join(folder, name) if folder else name
            if fits(full):
                return full
    return None


def get_terminal_size(fallback=(80, 24)):
    """How many letters fit side by side in the window, and how many
    lines."""
    def given(name):
        try:
            return int(os.environ[name])
        except (KeyError, ValueError):
            return 0

    columns = given("COLUMNS")
    lines = given("LINES")
    if columns <= 0 or lines <= 0:
        try:
            size = os.get_terminal_size(1)
        except OSError:
            size = os.terminal_size(fallback)
        if columns <= 0:
            columns = size[0] or fallback[0]
        if lines <= 0:
            lines = size[1] or fallback[1]
    return os.terminal_size((columns, lines))


# ---------------------------------------------------------------- archives

_ARCHIVES = {"zip": "ZIP file", "tar": "uncompressed tar file",
             "gztar": "gzip'ed tar-file"}


def get_archive_formats():
    return sorted(_ARCHIVES.items())


def make_archive(base_name, format, root_dir=None, base_dir=None, verbose=0,
                 dry_run=0, owner=None, group=None, logger=None):
    """Puts a folder into one file."""
    if format not in _ARCHIVES:
        raise ValueError("unknown archive format '" + str(format) + "'")
    if format != "zip":
        raise NotImplementedError("Osumium can only make archives of the kind "
                                  "zip")
    import zipfile
    name = os.path.abspath(os.fspath(base_name)) + ".zip"
    if os.path.dirname(name) and not os.path.exists(os.path.dirname(name)):
        os.makedirs(os.path.dirname(name))
    top = os.fspath(root_dir) if root_dir is not None else os.curdir
    start = os.path.normpath(os.path.join(top, base_dir or os.curdir))
    with zipfile.ZipFile(name, "w", zipfile.ZIP_DEFLATED) as archive:
        inside = os.path.normpath(base_dir or os.curdir)
        if inside != os.curdir:
            archive.write(start, inside)
        for folder, folders, files in os.walk(start):
            folders.sort()
            for x in folders + files:
                full = os.path.join(folder, x)
                if os.path.abspath(full) == name:
                    continue
                if x in folders or os.path.isfile(full):
                    archive.write(full, os.path.normpath(
                        os.path.relpath(full, top)))
    return name


def get_unpack_formats():
    return [("zip", [".zip"], "ZIP file")]


def unpack_archive(filename, extract_dir=None, format=None, *, filter=None):
    """Takes everything out of an archive."""
    filename = os.fspath(filename)
    if extract_dir is None:
        extract_dir = os.getcwd()
    if format is None:
        if not filename.lower().endswith(".zip"):
            raise ReadError("Unknown archive format '" + filename + "'")
    elif format != "zip":
        raise ValueError("Unknown unpack format '" + str(format) + "'")
    import zipfile
    if not zipfile.is_zipfile(filename):
        raise ReadError(filename + " is not a zip file")
    with zipfile.ZipFile(filename) as archive:
        archive.extractall(extract_dir)
