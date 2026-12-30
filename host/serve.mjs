// Shows the windows of a program in a browser on the same computer, with
// Node.js. An executable does that itself, in the same way:
// ../runtime/server.os says how the page and the program talk.

import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { createServer } from "node:http";

// So long the page may be gone before the program ends: it is also gone for a
// moment when somebody loads it again.
const AWAY_MS = 2000;

const POLICY = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; connect-src 'self'";

const part = (name) => readFileSync(new URL(`../runtime/page/${name}`, import.meta.url), "utf8");

function pageFor(title) {
  const parts = {
    policy: POLICY,
    title: title.replace(/&/g, "&amp;").replace(/</g, "&lt;"),
    style: part("devices.css") + part("window.css"),
    program: "",
    script: `${part("window.js").replace(/^export /gm, "")}\n${part("served.js")}`,
  };
  return part("window.html").replace(/\{\{(\w+)\}\}/g, (_, name) => parts[name]);
}

// The command that opens the address on Windows, as page/open.sh does it
// elsewhere: in the browser that BROWSER names, as a window of its own when
// Edge is there, and otherwise in the browser that opens links.
export function onWindows(address, env, isThere) {
  if (env.BROWSER) return ["cmd", ["/c", "start", "", env.BROWSER, address]];
  const edge = [env["ProgramFiles(x86)"], env.ProgramFiles]
    .map((folder) => `${folder}\\Microsoft\\Edge\\Application\\msedge.exe`).find(isThere);
  return edge ? [edge, [`--app=${address}`]] : ["cmd", ["/c", "start", "", address]];
}

function openPage(address) {
  const [command, args] = process.platform === "win32"
    ? onWindows(address, process.env, existsSync)
    : ["sh", ["-c", part("open.sh"), address]];
  spawn(command, args, { detached: true, stdio: "ignore" }).on("error", () => {}).unref();
}

// Shows the windows of a program (see `open` in osumium.mjs) until nobody looks
// at them any more, or until the program ends. Returns the number that it
// ends with.
//   tell  gets the line that says where the page is
export function showWindows(program, { tell = (line) => console.error(line) } = {}) {
  const path = `/${randomBytes(16).toString("hex")}/`;
  const title = program.name.split(/[/\\]/).at(-1).split(".")[0];
  const looking = new Set();
  let away = null;

  return new Promise((resolve, reject) => {
    const server = createServer(async (request, response) => {
      const here = `127.0.0.1:${server.address().port}`;
      const { method, url, headers } = request;
      // Another page in the browser cannot ask under a name that leads here,
      // and no other page can send anything.
      const known = headers.host === here && [undefined, `http://${here}`].includes(headers.origin);
      const send = (type, text) => {
        response.writeHead(200, {
          "Content-Type": type,
          "Content-Length": Buffer.byteLength(text),
          "Cache-Control": "no-store",
          "X-Content-Type-Options": "nosniff",
          "X-Frame-Options": "DENY",
          "Referrer-Policy": "no-referrer",
        });
        response.end(text);
      };
      if (known && url === path && method === "GET") {
        away?.refresh();
        send("text/html; charset=utf-8", pageFor(title));
      } else if (known && url === path && method === "POST") {
        const parts = [];
        for await (const some of request) parts.push(some);
        const found = program.answer(JSON.parse(Buffer.concat(parts).toString()));
        send("application/json", JSON.stringify(found));
        if (found.ended !== null) response.on("close", () => end(found.ended));
      } else if (known && url === `${path}alive` && method === "GET") {
        response.writeHead(200, { "Content-Type": "text/event-stream", "Cache-Control": "no-store" });
        response.write("retry: 300\n\n");
        clearTimeout(away);
        away = null;
        looking.add(response);
        response.on("close", () => {
          looking.delete(response);
          if (looking.size === 0) away = setTimeout(() => end(0), AWAY_MS);
        });
      } else {
        response.writeHead(404, { "Content-Length": 0 });
        response.end();
      }
    });
    const end = (code) => {
      clearTimeout(away);
      server.close();
      server.closeAllConnections();
      resolve(code);
    };
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = `http://127.0.0.1:${server.address().port}${path}`;
      const { words, ended } = program.answer([]);
      if (ended !== null) {
        end(ended);
        return;
      }
      tell(words.here.replace("{}", address));
      openPage(address);
    });
  });
}
