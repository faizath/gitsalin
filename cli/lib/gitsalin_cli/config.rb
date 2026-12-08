require "json"
require "fileutils"

module GitsalinCli
  # Server URL and API key, from flags, then GITSALIN_URL / GITSALIN_API_KEY, then the
  # config file `gitsalin login` writes.
  class Config
    attr_reader :path

    def self.default_path(env)
      return env["GITSALIN_CONFIG"] if env["GITSALIN_CONFIG"].to_s != ""

      base = env["XDG_CONFIG_HOME"].to_s != "" ? env["XDG_CONFIG_HOME"] : File.join(Dir.home, ".config")
      File.join(base, "gitsalin", "config.json")
    end

    def initialize(path:, env:, url: nil, api_key: nil)
      @path = path
      @env = env
      @flag_url = url
      @flag_api_key = api_key
    end

    def url
      first_present(@flag_url, @env["GITSALIN_URL"], file["url"])&.chomp("/")
    end

    def api_key
      first_present(@flag_api_key, @env["GITSALIN_API_KEY"], file["api_key"])
    end

    # Written readable by the owner only, since it holds the API key.
    def save(url:, api_key:)
      FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
      File.open(path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |f|
        f.write(JSON.pretty_generate({ "url" => url, "api_key" => api_key }))
      end
      File.chmod(0o600, path)
      @file = nil
    end

    private

    def file
      @file ||= File.exist?(path) ? JSON.parse(File.read(path)) : {}
    rescue JSON::ParserError
      raise UsageError, "config file #{path} is not valid JSON"
    end

    def first_present(*values)
      values.find { |v| v.to_s != "" }
    end
  end
end
