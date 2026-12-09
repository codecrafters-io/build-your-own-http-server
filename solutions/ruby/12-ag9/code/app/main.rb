require "socket"

server = TCPServer.new("127.0.0.1", 4221)
loop do
  client = server.accept
  begin
    while (line = client.gets)
      path = line.split(" ")[1]
      headers = {}
      while (line = client.gets) && line != "\r\n"
        key, value = line.split(":", 2)
        headers[key.downcase] = value.to_s.strip
      end
      break unless line
      length = Integer(headers.fetch("content-length", "0"))
      client.read(length) if length > 0
      status, body = "200 OK", ""
      if path.start_with?("/echo/")
        body = path[6..]
      elsif path == "/user-agent"
        body = headers.fetch("user-agent", "")
      elsif path != "/"
        status = "404 Not Found"
      end
      encoding = false && headers["accept-encoding"] == "gzip" ? "Content-Encoding: gzip\r\n" : ""
      close = headers["connection"].to_s.downcase == "close"
      client.write("HTTP/1.1 #{status}\r\nContent-Type: text/plain\r\nContent-Length: #{body.bytesize}\r\n#{encoding}#{close ? "Connection: close\r\n" : ""}\r\n#{body}")
      break if close
    end
  rescue IOError, SystemCallError => error
    warn(error.message)
  ensure
    client.close
  end
end
