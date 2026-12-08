module GitsalinCli
  # Exit statuses, stable so scripts and agents can branch on them.
  EXIT_CODES = {
    "ok" => 0,
    "usage" => 2,
    "auth" => 3,
    "not_found" => 4,
    "validation" => 5,
    "server" => 6,
    "sync_failed" => 7
  }.freeze

  # A failure reported as `{"error": ..., "code": ...}` on stderr with a matching exit status.
  class Error < StandardError
    attr_reader :code, :details

    def initialize(message, code:, details: nil)
      super(message)
      @code = code
      @details = details
    end

    def exit_status
      EXIT_CODES.fetch(code)
    end

    def to_h
      { "error" => message, "code" => code, "details" => details }.compact
    end
  end

  class UsageError < Error
    def initialize(message, details: nil)
      super(message, code: "usage", details: details)
    end
  end

  # A non-2xx answer from the gitsalin API.
  class ApiError < Error
    attr_reader :http_status

    def self.from_response(http_status, body)
      message = (body["error"] if body.is_a?(Hash)) || "HTTP #{http_status}"
      new(message, http_status: http_status)
    end

    def initialize(message, http_status:)
      @http_status = http_status
      super(message, code: code_for(http_status), details: { "http_status" => http_status })
    end

    private

    def code_for(status)
      case status
      when 401, 403 then "auth"
      when 404 then "not_found"
      when 400..499 then "validation"
      else "server"
      end
    end
  end
end
