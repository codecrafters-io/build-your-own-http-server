<?php
$server = stream_socket_server("tcp://127.0.0.1:4221", $errno, $error);
if (!$server) throw new RuntimeException($error);
while ($client = stream_socket_accept($server, -1)) {
    while (($line = fgets($client)) !== false) {
        $path = explode(" ", trim($line))[1] ?? "/";
        $headers = [];
        while (($line = fgets($client)) !== false && $line !== "\r\n") {
            $pair = explode(":", $line, 2);
            if (count($pair) === 2) $headers[strtolower($pair[0])] = trim($pair[1]);
        }
        if ($line === false) break;
        $remaining = (int)($headers["content-length"] ?? 0);
        while ($remaining > 0) {
            $part = fread($client, $remaining);
            if ($part === false || $part === "") break 2;
            $remaining -= strlen($part);
        }
        $status = "200 OK"; $body = "";
        if (str_starts_with($path, "/echo/")) $body = substr($path, 6);
        elseif ($path === "/user-agent") $body = $headers["user-agent"] ?? "";
        elseif ($path !== "/") $status = "404 Not Found";
        $encoding = false && ($headers["accept-encoding"] ?? "") === "gzip" ? "Content-Encoding: gzip\r\n" : "";
        $close = strtolower($headers["connection"] ?? "") === "close";
        $response = "HTTP/1.1 $status\r\nContent-Type: text/plain\r\nContent-Length: " . strlen($body) . "\r\n" . $encoding . ($close ? "Connection: close\r\n" : "") . "\r\n" . $body;
        while ($response !== "") {
            $count = fwrite($client, $response);
            if ($count === false || $count === 0) break 2;
            $response = substr($response, $count);
        }
        if ($close) break;
    }
    fclose($client);
}
