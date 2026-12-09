defmodule Server do
  use Application

  def start(_type, _args) do
    Supervisor.start_link([{Task, fn -> listen() end}], strategy: :one_for_one)
  end

  def listen do
    {:ok, listener} = :gen_tcp.listen(4221, [:binary, active: false, reuseaddr: true, packet: :line])
    accept(listener)
  end

  defp accept(listener) do
    {:ok, client} = :gen_tcp.accept(listener)
    serve(client)
    :gen_tcp.close(client)
    accept(listener)
  end

  defp headers(client, result) do
    case :gen_tcp.recv(client, 0) do
      {:ok, "\r\n"} -> {:ok, result}
      {:ok, line} ->
        case String.split(line, ":", parts: 2) do
          [key, value] -> headers(client, Map.put(result, String.downcase(key), String.trim(value)))
          _ -> {:error, :invalid_header}
        end
      error -> error
    end
  end

  defp serve(client) do
    with {:ok, line} <- :gen_tcp.recv(client, 0),
         [_method, path, _version] <- String.split(String.trim(line), " "),
         {:ok, fields} <- headers(client, %{}) do
      {status, body} = cond do
        String.starts_with?(path, "/echo/") -> {"200 OK", String.slice(path, 6..-1//1)}
        path == "/user-agent" -> {"200 OK", Map.get(fields, "user-agent", "")}
        path == "/" -> {"200 OK", ""}
        true -> {"404 Not Found", ""}
      end
      encoding = if false and fields["accept-encoding"] == "gzip", do: "Content-Encoding: gzip\r\n", else: ""
      close = String.downcase(Map.get(fields, "connection", "")) == "close"
      connection = if close, do: "Connection: close\r\n", else: ""
      response = "HTTP/1.1 #{status}\r\nContent-Type: text/plain\r\nContent-Length: #{byte_size(body)}\r\n#{encoding}#{connection}\r\n#{body}"
      case :gen_tcp.send(client, response) do
        :ok -> if not close, do: serve(client)
        _ -> :ok
      end
    else
      _ -> :ok
    end
  end

  def main(_args) do
    {:ok, _} = Application.ensure_all_started(:codecrafters_http_server)
    Process.sleep(:infinity)
  end
end
