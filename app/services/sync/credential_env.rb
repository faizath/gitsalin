# Builds the per-invocation environment that lets git authenticate to a remote
# without ever placing secrets in argv or the remote URL (PRD/06 §3).
#
#  - PAT/HTTPS: a temporary GIT_ASKPASS script echoes the token from an env var;
#    the URL carries only a username.
#  - SSH: the private key is written to a 0600 temp file referenced via
#    GIT_SSH_COMMAND, with host keys accepted on first use (TOFU) — never disabled.
#
# All temp files live under a private dir and are removed after the block returns.
# Live secret values are registered with LogRedactor for the duration (defense in depth).
module Sync
  module CredentialEnv
    module_function

    # Yields { env:, url: } for the given remote/credential and cleans up afterwards.
    def with(remote)
      credential = remote.credential
      Dir.mktmpdir("gitsalin-cred") do |dir|
        File.chmod(0o700, dir)
        if credential.nil?
          # Public remote, no auth.
          yield({ env: {}, url: remote.url })
        elsif credential.ssh?
          with_ssh(dir, remote, credential) { |ctx| yield ctx }
        else
          with_pat(dir, remote, credential) { |ctx| yield ctx }
        end
      end
    end

    def with_pat(dir, remote, credential)
      token = credential.secret.to_s
      username = credential.username.presence || "x-access-token"
      askpass = File.join(dir, "askpass.sh")
      # git calls this for BOTH username and password prompts; return token for
      # password, username otherwise. It reads values from the environment only.
      File.write(askpass, <<~SH)
        #!/usr/bin/env bash
        case "$1" in
          *Username*) printf '%s' "$GITSALIN_GIT_USER" ;;
          *) printf '%s' "$GITSALIN_GIT_PASS" ;;
        esac
      SH
      File.chmod(0o700, askpass)

      env = {
        "GIT_ASKPASS" => askpass,
        "GITSALIN_GIT_USER" => username,
        "GITSALIN_GIT_PASS" => token,
      }
      LogRedactor.with_secrets(token) do
        yield({ env: env, url: inject_username(remote.url, username) })
      end
    end

    def with_ssh(dir, remote, credential)
      keyfile = File.join(dir, "id")
      File.write(keyfile, ensure_trailing_newline(credential.secret.to_s))
      File.chmod(0o600, keyfile)
      known_hosts = File.join(dir, "known_hosts")
      File.write(known_hosts, "")

      ssh = [
        "ssh",
        "-i", keyfile,
        "-o", "IdentitiesOnly=yes",
        "-o", "StrictHostKeyChecking=accept-new", # TOFU; never 'no' (PRD/06 §3)
        "-o", "UserKnownHostsFile=#{known_hosts}",
        "-o", "BatchMode=yes",
      ].join(" ")

      env = { "GIT_SSH_COMMAND" => ssh }
      LogRedactor.with_secrets(credential.secret.to_s) do
        yield({ env: env, url: remote.url })
      end
    end

    # Put the username (no secret) into an https URL so askpass supplies the password.
    def inject_username(url, username)
      return url unless url.to_s.start_with?("http://", "https://")
      uri = URI.parse(url)
      uri.user = URI.encode_www_form_component(username)
      uri.to_s
    rescue URI::InvalidURIError
      url
    end

    def ensure_trailing_newline(str)
      str.end_with?("\n") ? str : "#{str}\n"
    end
  end
end
