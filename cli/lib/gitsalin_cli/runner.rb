module GitsalinCli
  # What a command's handler gets: parsed options and arguments, config, I/O, and a
  # clock it can be tested with.
  class Context
    attr_reader :opts, :args, :config, :stdin
    attr_accessor :exit_status

    def initialize(opts:, args:, config:, stdin:, sleeper:, clock:)
      @opts = opts
      @args = args
      @config = config
      @stdin = stdin
      @sleeper = sleeper
      @clock = clock
    end

    def client
      @client ||= Client.new(url: config.url, api_key: config.api_key)
    end

    def now
      @clock.call
    end

    def sleep(seconds)
      @sleeper.call(seconds)
    end
  end

  # Parses argv, runs one command, and returns the exit status. Results go to stdout as
  # JSON (or tables with --human); errors go to stderr as {"error", "code"} JSON.
  class Runner
    GLOBAL_OPTIONS = [
      Command::Option.new(name: :url, switch: "--url URL", type: :string,
                          description: "gitsalin server URL (or GITSALIN_URL, or `gitsalin login`)"),
      Command::Option.new(name: :api_key, switch: "--api-key KEY", type: :string,
                          description: "API key (or GITSALIN_API_KEY, or `gitsalin login`)"),
      Command::Option.new(name: :config, switch: "--config PATH", type: :string,
                          description: "Config file (default ~/.config/gitsalin/config.json, or GITSALIN_CONFIG)"),
      Command::Option.new(name: :human, switch: "--human", type: :boolean,
                          description: "Print tables instead of JSON"),
      Command::Option.new(name: :fields, switch: "--fields LIST", type: :string,
                          description: "Comma-separated keys to keep in each record")
    ].freeze

    def initialize(stdout: $stdout, stderr: $stderr, stdin: $stdin, env: ENV,
                   sleeper: ->(s) { Kernel.sleep(s) }, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @stdout = stdout
      @stderr = stderr
      @stdin = stdin
      @env = env
      @sleeper = sleeper
      @clock = clock
      @output = Output.new
    end

    def run(argv)
      argv = argv.dup
      return help(argv.drop(1)) if argv.empty? || argv.first == "help" || %w[-h --help].include?(argv.first)
      return run(%w[version]) if argv == %w[--version]

      command, rest = find_command(argv)
      opts = {}
      globals = {}
      wants_help = false
      parser = command.build_parser(opts) do |p|
        GLOBAL_OPTIONS.each { |o| p.on(o.switch, o.description) { |v| globals[o.name] = v } }
        p.on("-h", "--help") { wants_help = true }
      end
      positionals = parser.parse(rest)
      @output = Output.new(human: globals[:human], fields: globals[:fields]&.split(",")&.map(&:strip))
      return print_help(command) if wants_help

      context = Context.new(opts: opts, args: bind_args(command, positionals), config: config_for(globals),
                            stdin: @stdin, sleeper: @sleeper, clock: @clock)
      check_options!(command, opts)
      data = command.handler.call(context)
      @stdout.puts(@output.render(data)) unless data.nil?
      context.exit_status || 0
    rescue OptionParser::ParseError => e
      fail_with(UsageError.new(e.message, details: command && { "usage" => command.usage }))
    rescue Error => e
      fail_with(e)
    end

    def self.schema
      {
        "name" => "gitsalin",
        "version" => VERSION,
        "output" => "JSON on stdout (tables with --human); errors as {\"error\",\"code\"} JSON on stderr",
        "exit_codes" => EXIT_CODES,
        "global_options" => GLOBAL_OPTIONS.map(&:to_h),
        "commands" => Commands.all.map(&:to_h)
      }
    end

    private

    def find_command(argv)
      two = argv.first(2).join(" ")
      return [ Commands::REGISTRY[two], argv.drop(2) ] if Commands::REGISTRY.key?(two)
      return [ Commands::REGISTRY[argv.first], argv.drop(1) ] if Commands::REGISTRY.key?(argv.first)

      group = Commands.all.map(&:path).select { |p| p.start_with?("#{argv.first} ") }
      message = group.any? ? "unknown #{argv.first} command" : "unknown command: #{argv.first(2).join(' ')}"
      raise UsageError.new(message, details: { "commands" => group.any? ? group : Commands.all.map(&:path) })
    end

    def bind_args(command, positionals)
      if positionals.size != command.args.size
        expected = command.args.map { |a| "<#{a.name}>" }.join(" ")
        raise UsageError.new("expected #{command.args.size} argument(s): #{expected.empty? ? 'none' : expected}",
                             details: { "usage" => command.usage })
      end
      command.args.map(&:name).zip(positionals).to_h
    end

    def check_options!(command, opts)
      missing = command.options.select { |o| o.required && opts[o.name].nil? }.map(&:flag)
      if missing.any?
        raise UsageError.new("missing required option(s): #{missing.join(', ')}", details: { "usage" => command.usage })
      end
      return unless command.destructive && !opts[:yes]

      raise UsageError.new("#{command.path} is destructive; pass --yes to confirm", details: { "usage" => command.usage })
    end

    def config_for(globals)
      Config.new(path: globals[:config] || Config.default_path(@env), env: @env,
                 url: globals[:url], api_key: globals[:api_key])
    end

    def help(rest)
      if rest.include?("--json")
        @stdout.puts(JSON.generate(self.class.schema))
        return 0
      end
      return print_help(find_command(rest).first) if rest.any?

      @stdout.puts(top_level_help)
      0
    rescue Error => e
      fail_with(e)
    end

    def print_help(command)
      @stdout.puts(command.help_text(GLOBAL_OPTIONS))
      0
    end

    def top_level_help
      width = Commands.all.map { |c| c.path.length }.max
      lines = [
        "gitsalin #{VERSION}: command-line client for the gitsalin API, built for scripts and coding agents.",
        "",
        "Usage: gitsalin <command> [arguments] [options]",
        "",
        "Commands:",
        *Commands.all.map { |c| "  #{c.path.ljust(width)}  #{c.summary}" },
        "",
        "Global options:",
        *GLOBAL_OPTIONS.map { |o| format("  %-20s %s", o.switch, o.description) },
        "",
        "Output: JSON on stdout; errors as {\"error\", \"code\"} JSON on stderr.",
        "Exit codes: #{EXIT_CODES.map { |k, v| "#{v} #{k}" }.join(', ')}.",
        "",
        "Run `gitsalin <command> --help` for details, or `gitsalin help --json` for every command as JSON."
      ]
      lines.join("\n")
    end

    def fail_with(error)
      @stderr.puts(@output.render_error(error))
      error.exit_status
    end
  end
end
