require "minitest/autorun"
require "json"
require "socket"
require "stringio"
require "tmpdir"
require "gitsalin_cli"

# A minimal HTTP/1.1 server on 127.0.0.1 that records requests and answers from a
# route table, so the CLI's real Net::HTTP client is exercised end to end.
class FakeApi
  Request = Struct.new(:method, :path, :query, :headers, :body, keyword_init: true) do
    def json = body.to_s.empty? ? nil : JSON.parse(body)
  end

  attr_reader :requests

  def initialize
    @routes = {}
    @requests = []
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { serve(@server.accept) } }
  end

  def url
    "http://127.0.0.1:#{@server.addr[1]}"
  end

  def on(method, path, status: 200, body: nil)
    @routes["#{method} #{path}"] = [ [ status, body ] ]
  end

  # Serves these [status, body] pairs in order, repeating the last one.
  def sequence(method, path, responses)
    @routes["#{method} #{path}"] = responses.dup
  end

  def stop
    @thread.kill
    @server.close
  end

  private

  def serve(socket)
    method, target = socket.gets.to_s.split(" ")
    headers = {}
    while (line = socket.gets) && line != "\r\n"
      name, value = line.chomp.split(": ", 2)
      headers[name.downcase] = value
    end
    body = socket.read(headers["content-length"].to_i) if headers["content-length"]
    path, query = target.to_s.split("?", 2)
    @requests << Request.new(method: method, path: path, query: URI.decode_www_form(query.to_s).to_h,
                             headers: headers, body: body)
    responses = @routes.fetch("#{method} #{path}", [ [ 404, { "error" => "no route" } ] ])
    status, payload = responses.size > 1 ? responses.shift : responses.first
    text = payload.nil? ? "" : JSON.generate(payload)
    socket.write("HTTP/1.1 #{status} X\r\nContent-Type: application/json\r\nContent-Length: #{text.bytesize}\r\nConnection: close\r\n\r\n#{text}")
  ensure
    socket.close
  end
end

module CliTestHelper
  Result = Struct.new(:status, :stdout, :stderr, keyword_init: true) do
    def json = JSON.parse(stdout)
    def error = JSON.parse(stderr)
  end

  def run_cli(*argv, env: {}, stdin: "", clock: nil, sleeper: ->(_) { })
    stdout = StringIO.new
    stderr = StringIO.new
    env = { "GITSALIN_CONFIG" => File.join(@home, "config.json") }.merge(env)
    runner = GitsalinCli::Runner.new(stdout: stdout, stderr: stderr, stdin: StringIO.new(stdin), env: env,
                                     sleeper: sleeper, clock: clock || -> { 0 })
    status = runner.run(argv)
    Result.new(status: status, stdout: stdout.string, stderr: stderr.string)
  end

  def with_api
    @home = Dir.mktmpdir("gitsalin-cli-test")
    @api = FakeApi.new
    yield
  ensure
    @api&.stop
    FileUtils.rm_rf(@home) if @home
  end

  def auth
    [ "--url", @api.url, "--api-key", "gsk_test" ]
  end
end
