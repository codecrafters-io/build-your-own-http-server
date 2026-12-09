import net from "node:net";

net.createServer((client) => {
  let buffered = Buffer.alloc(0);
  client.on("error", (error) => console.error(error.message));
  client.on("data", (chunk) => {
    buffered = Buffer.concat([buffered, chunk]);
    while (true) {
      const boundary = buffered.indexOf("\r\n\r\n");
      if (boundary < 0) return;
      const [first, ...lines] = buffered.subarray(0, boundary).toString().split("\r\n");
      const path = first.split(" ")[1];
      const headers = new Map(lines.map((line) => {
        const colon = line.indexOf(":");
        return [line.slice(0, colon).toLowerCase(), line.slice(colon + 1).trim()];
      }));
      const size = Number(headers.get("content-length") ?? 0);
      if (!Number.isSafeInteger(size) || size < 0) { client.destroy(); return; }
      if (buffered.length < boundary + 4 + size) return;
      buffered = buffered.subarray(boundary + 4 + size);
      const body = Buffer.from(path.startsWith("/echo/") ? path.slice(6) : path === "/user-agent" ? headers.get("user-agent") ?? "" : "");
      const status = path === "/" || path.startsWith("/echo/") || path === "/user-agent" ? "200 OK" : "404 Not Found";
      const encoding = false && headers.get("accept-encoding") === "gzip" ? "Content-Encoding: gzip\r\n" : "";
      const closing = headers.get("connection")?.toLowerCase() === "close";
      const connection = closing ? "Connection: close\r\n" : "";
      const head = Buffer.from(`HTTP/1.1 ${status}\r\nContent-Type: text/plain\r\nContent-Length: ${body.length}\r\n${encoding}${connection}\r\n`);
      client.write(Buffer.concat([head, body]));
      if (closing) { client.end(); return; }
    }
  });
}).listen(4221, "127.0.0.1");
