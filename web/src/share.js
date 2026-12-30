// A program as a part of a link, and as a file.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

async function through(stream, bytes) {
  const packed = new Blob([bytes]).stream().pipeThrough(stream);
  return new Uint8Array(await new Response(packed).arrayBuffer());
}

// The text files go with the program; pictures would make the link too long.
export async function linkOf({ name, program, files }) {
  const texts = Object.entries(files).filter(([, data]) => typeof data === "string");
  const about = { name, program, ...(texts.length > 0 && { files: Object.fromEntries(texts) }) };
  const bytes = await through(new CompressionStream("deflate-raw"), encoder.encode(JSON.stringify(about)));
  let text = "";
  for (const byte of bytes) text += String.fromCharCode(byte);
  const code = btoa(text).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
  return `${location.href.split("#")[0]}#p=${code}`;
}

// The program of a link; null if it has none.
export async function fromLink(hash) {
  const code = /^#p=([\w-]+)$/.exec(hash)?.[1];
  if (!code) return null;
  try {
    const text = atob(code.replaceAll("-", "+").replaceAll("_", "/"));
    const bytes = Uint8Array.from(text, (c) => c.charCodeAt(0));
    const { name, program, files = {} } = JSON.parse(
      decoder.decode(await through(new DecompressionStream("deflate-raw"), bytes)));
    if (typeof name !== "string" || typeof program !== "string") return null;
    const texts = Object.entries(files).filter(([, data]) => typeof data === "string");
    return { name, program, files: Object.fromEntries(texts), example: null };
  } catch {
    // A part of the link was lost.
    return null;
  }
}

// Gives somebody a file.
export function handOver(name, data) {
  const url = URL.createObjectURL(new Blob([data]));
  const link = document.createElement("a");
  link.href = url;
  link.download = name.split("/").at(-1);
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}
