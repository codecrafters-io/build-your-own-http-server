using System.Net;
using System.Net.Sockets;
using System.Text;

var server = new TcpListener(IPAddress.Loopback, 4221);
server.Server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
server.Start();
while (true) {
    using var client = server.AcceptTcpClient();
    using var stream = client.GetStream();
    using var reader = new StreamReader(stream, Encoding.UTF8, leaveOpen: true);
    try {
        string? first;
        while ((first = reader.ReadLine()) is not null) {
            var words = first.Split(' ');
            if (words.Length < 2) break;
            var path = words[1];
            var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            string? line;
            while ((line = reader.ReadLine()) is not null && line != "") {
                var colon = line.IndexOf(':');
                if (colon >= 0) headers[line[..colon]] = line[(colon + 1)..].Trim();
            }
            if (line is null) break;
            var body = Encoding.UTF8.GetBytes(path.StartsWith("/echo/") ? path[6..] : path == "/user-agent" ? headers.GetValueOrDefault("User-Agent", "") : "");
            var status = path == "/" || path.StartsWith("/echo/") || path == "/user-agent" ? "200 OK" : "404 Not Found";
            var encoding = false && headers.GetValueOrDefault("Accept-Encoding") == "gzip" ? "Content-Encoding: gzip\r\n" : "";
            var closing = string.Equals(headers.GetValueOrDefault("Connection"), "close", StringComparison.OrdinalIgnoreCase);
            var connection = closing ? "Connection: close\r\n" : "";
            stream.Write(Encoding.UTF8.GetBytes($"HTTP/1.1 {status}\r\nContent-Type: text/plain\r\nContent-Length: {body.Length}\r\n{encoding}{connection}\r\n"));
            stream.Write(body);
            if (closing) break;
        }
    } catch (IOException error) { Console.Error.WriteLine(error.Message); }
}
