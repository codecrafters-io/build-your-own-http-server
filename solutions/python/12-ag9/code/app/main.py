import socket
import sys

with socket.socket() as server:
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(("127.0.0.1", 4221))
    server.listen()
    while True:
        client, _ = server.accept()
        with client, client.makefile("rb") as reader:
            try:
                while first := reader.readline():
                    words = first.decode().split()
                    if len(words) < 2:
                        break
                    path, headers = words[1], {}
                    while (line := reader.readline()) not in [b"\r\n", b""]:
                        key, value = line.decode().split(":", 1)
                        headers[key.lower()] = value.strip()
                    if not line:
                        break
                    size = int(headers.get("content-length", "0"))
                    if size > 0:
                        reader.read(size)
                    status, body = "200 OK", ""
                    if path.startswith("/echo/"):
                        body = path[6:]
                    elif path == "/user-agent":
                        body = headers.get("user-agent", "")
                    elif path != "/":
                        status = "404 Not Found"
                    body = body.encode()
                    encoding = "Content-Encoding: gzip\r\n" if False and headers.get("accept-encoding") == "gzip" else ""
                    closing = headers.get("connection", "").lower() == "close"
                    connection = "Connection: close\r\n" if closing else ""
                    head = f"HTTP/1.1 {status}\r\nContent-Type: text/plain\r\nContent-Length: {len(body)}\r\n{encoding}{connection}\r\n"
                    client.sendall(head.encode() + body)
                    if closing:
                        break
            except (OSError, ValueError) as error:
                print(error, file=sys.stderr)
