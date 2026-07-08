# Tests remote reachability/access with a lightweight `git ls-remote` (PRD/01 FR-025).
# Returns [ok(Boolean), redacted_message(String)].
module RemoteTester
  module_function

  def check(remote)
    Sync::CredentialEnv.with(remote) do |ctx|
      Git::Command.run(["ls-remote", "--heads", ctx[:url]], env: ctx[:env], timeout: 30)
    end
    [true, "connection OK"]
  rescue Git::CommandError => e
    [false, humanize(e.output.to_s)]
  rescue StandardError => e
    [false, LogRedactor.redact(e.message.to_s)]
  end

  def humanize(output)
    case output
    when /Authentication failed|could not read Username|Permission denied|403/i
      "authentication failed — check the credential"
    when /Could not resolve host|unable to access|Connection refused|timed out/i
      "unreachable — check the URL/network"
    when /Host key verification failed/i
      "SSH host key verification failed"
    else
      LogRedactor.redact(output.lines.last&.strip.to_s.presence || "connection failed")
    end
  end
end
