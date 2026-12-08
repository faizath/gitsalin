require "optparse"

module GitsalinCli
  # One CLI command, declared once: the parser, `--help`, and `help --json` are all
  # generated from this declaration.
  class Command
    Arg = Struct.new(:name, :description, keyword_init: true)
    Option = Struct.new(:name, :switch, :type, :description, :required, :values, keyword_init: true) do
      def flag = switch.split(/[ =]/).first.sub("[no-]", "")

      def to_h
        { "flag" => flag, "switch" => switch, "type" => type.to_s, "required" => required,
          "values" => values, "description" => description }.compact
      end
    end

    attr_reader :path, :summary, :args, :options, :examples, :handler
    attr_accessor :description, :destructive

    def initialize(path, summary)
      @path = path
      @summary = summary
      @args = []
      @options = []
      @examples = []
      @destructive = false
    end

    def arg(name, description)
      @args << Arg.new(name: name, description: description)
    end

    # type: :string, :integer, :boolean (a --[no-]flag pair), :list (repeatable), :enum (needs values:)
    def option(name, switch, description, type: :string, required: false, values: nil)
      @options << Option.new(name: name, switch: switch, type: type, description: description,
                             required: required, values: values)
    end

    def example(text)
      @examples << text
    end

    def run(&block)
      @handler = block
    end

    # Destructive commands refuse to run without --yes.
    def confirm!
      @destructive = true
      option :yes, "--yes", "Confirm this destructive action", type: :boolean
    end

    def usage
      positional = args.map { |a| "<#{a.name}>" }.join(" ")
      required = options.select(&:required).map { |o| o.switch }.join(" ")
      [ "gitsalin #{path}", positional, required, "[options]" ].reject(&:empty?).join(" ")
    end

    def build_parser(into)
      OptionParser.new do |parser|
        parser.banner = "Usage: #{usage}"
        options.each do |o|
          case o.type
          when :integer then parser.on(o.switch, Integer, o.description) { |v| into[o.name] = v }
          when :boolean then parser.on(o.switch, o.description) { |v| into[o.name] = v }
          when :list then parser.on(o.switch, o.description) { |v| (into[o.name] ||= []) << v }
          when :enum then parser.on(o.switch, o.values, o.description) { |v| into[o.name] = v }
          else parser.on(o.switch, o.description) { |v| into[o.name] = v }
          end
        end
        yield parser if block_given?
      end
    end

    def to_h
      { "command" => path, "summary" => summary, "description" => description, "destructive" => destructive,
        "usage" => usage,
        "arguments" => args.map { |a| { "name" => a.name, "description" => a.description } },
        "options" => options.map(&:to_h), "examples" => examples }.compact
    end

    def help_text(global_options)
      lines = [ "Usage: #{usage}", "", summary ]
      lines += [ "", description ] if description
      if args.any?
        lines += [ "", "Arguments:" ] + args.map { |a| format("  %-22s %s", "<#{a.name}>", a.description) }
      end
      if options.any?
        lines += [ "", "Options:" ] + options.map { |o| option_line(o) }
      end
      lines += [ "", "Global options:" ] + global_options.map { |o| option_line(o) }
      lines += [ "", "Examples:" ] + examples.map { |e| "  #{e}" } if examples.any?
      lines.join("\n")
    end

    private

    def option_line(o)
      extra = o.values ? " (#{o.values.join('|')})" : ""
      extra += " [required]" if o.required
      format("  %-30s %s%s", o.switch, o.description, extra)
    end
  end
end
