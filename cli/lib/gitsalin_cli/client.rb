require "json"
require "net/http"
require "openssl"
require "uri"

module GitsalinCli
  # JSON client for the gitsalin /api/v1 endpoints.
  class Client
    NETWORK_ERRORS = [
      SocketError, SystemCallError, IOError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError
    ].freeze

    def initialize(url:, api_key:, timeout: 30)
      raise UsageError, "no server URL: pass --url, set GITSALIN_URL, or run `gitsalin login`" if url.to_s.empty?
      raise UsageError, "no API key: pass --api-key, set GITSALIN_API_KEY, or run `gitsalin login`" if api_key.to_s.empty?

      @base = URI(url)
      @api_key = api_key
      @timeout = timeout
    end

    def get(path, query = {})
      request(Net::HTTP::Get, path, query: query)
    end

    def post(path, body = {})
      request(Net::HTTP::Post, path, body: body)
    end

    def patch(path, body = {})
      request(Net::HTTP::Patch, path, body: body)
    end

    def delete(path)
      request(Net::HTTP::Delete, path)
    end

    # Escapes one path segment (ids contain ":").
    def self.segment(value)
      URI.encode_www_form_component(value.to_s).gsub("+", "%20")
    end

    private

    def request(klass, path, query: {}, body: nil)
      uri = @base.dup
      uri.path = "#{@base.path.chomp('/')}#{path}"
      query = query.reject { |_, v| v.nil? }
      uri.query = URI.encode_www_form(query) unless query.empty?

      req = klass.new(uri)
      req["Authorization"] = "Bearer #{@api_key}"
      req["Accept"] = "application/json"
      req["User-Agent"] = "gitsalin-cli/#{VERSION}"
      if body
        req["Content-Type"] = "application/json"
        req.body = JSON.generate(body.reject { |_, v| v.nil? })
      end

      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                     open_timeout: @timeout, read_timeout: @timeout) do |http|
        http.request(req)
      end
      parse(response)
    rescue *NETWORK_ERRORS => e
      raise Error.new("could not reach #{@base}: #{e.message}", code: "server")
    end

    def parse(response)
      status = response.code.to_i
      body = response.body.to_s.empty? ? nil : (JSON.parse(response.body) rescue response.body)
      raise ApiError.from_response(status, body) unless status.between?(200, 299)

      body
    end
  end
end
