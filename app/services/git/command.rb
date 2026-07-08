# Hardened wrapper around the system `git` binary (PRD/02 D3, PRD/06 §3).
#
# Safety properties:
#  - argv array only — never a shell string — so repo names/URLs/refs cannot inject.
#  - credentials are passed via env (askpass / GIT_SSH_COMMAND), never in argv or URLs.
#  - all captured output is redacted before it is returned or logged (PRD/06 §4).
#  - every invocation is time-bounded.
module Git
  class CommandError < StandardError
    attr_reader :status, :output
    def initialize(message, status: nil, output: nil)
      super(message)
      @status = status
      @output = output
    end
  end

  class TimeoutError < CommandError; end

  module Command
    DEFAULT_TIMEOUT = 300 # seconds

    module_function

    # Runs `git <args...>`. Returns redacted combined stdout+stderr on success.
    # Raises CommandError (with redacted output) on non-zero exit or timeout.
    def run(args, chdir: nil, env: {}, timeout: DEFAULT_TIMEOUT)
      full_env = base_env.merge(env.transform_keys(&:to_s))
      opts = {}
      opts[:chdir] = chdir if chdir

      require "open3"
      out = +""
      status = nil
      Open3.popen2e(full_env, "git", *args.map(&:to_s), **opts) do |stdin, stdout_err, wait_thr|
        stdin.close
        reader = Thread.new { stdout_err.each_line { |l| out << l } }
        unless wait_thr.join(timeout)
          Process.kill("KILL", wait_thr.pid) rescue nil
          reader.join(1)
          raise TimeoutError.new("git #{args.first} timed out after #{timeout}s",
                                 output: LogRedactor.redact(out))
        end
        reader.join
        status = wait_thr.value
      end

      redacted = LogRedactor.redact(out)
      unless status&.success?
        raise CommandError.new("git #{args.first} failed (exit #{status&.exitstatus})",
                               status: status&.exitstatus, output: redacted)
      end
      redacted
    end

    # Non-secret base environment for reproducible, non-interactive git.
    def base_env
      {
        "GIT_TERMINAL_PROMPT" => "0",  # never block on a credential prompt
        "GIT_CONFIG_NOSYSTEM" => "1",
        "LC_ALL" => "C",
      }
    end
  end
end
