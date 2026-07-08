# Boundary redaction for anything persisted to jobs, logs, remote errors, or
# notifications (PRD/06 §4, PRD/04 §10 invariant 5). Strips credential material and
# Authorization headers before storage — redaction happens at write time, not display.
module LogRedactor
  # userinfo in URLs: https://user:token@host -> https://user:REDACTED@host
  URL_USERINFO = %r{(://[^/\s:@]+:)[^/\s@]+@}
  # Authorization headers / bearer tokens
  AUTH_HEADER = /(authorization:\s*\S+\s+)\S+/i
  BEARER = /(bearer\s+)\S+/i
  # PEM private key blocks
  PEM_BLOCK = /-----BEGIN [^-]*PRIVATE KEY-----.*?-----END [^-]*PRIVATE KEY-----/m

  module_function

  def redact(text)
    return text if text.nil?
    out = text.dup
    out.gsub!(URL_USERINFO, '\1REDACTED@')
    out.gsub!(AUTH_HEADER, '\1REDACTED')
    out.gsub!(BEARER, '\1REDACTED')
    out.gsub!(PEM_BLOCK, "[REDACTED PRIVATE KEY]")
    # Redact any explicitly registered secret values (set per-operation).
    registered_secrets.each do |secret|
      next if secret.to_s.empty?
      out.gsub!(secret, "REDACTED")
    end
    out
  end

  # The sync engine registers live secret values for the duration of an operation
  # so even unexpected output cannot leak them (PRD/06 §3).
  def registered_secrets
    Thread.current[:gitsalin_redact_secrets] ||= []
  end

  def with_secrets(*secrets)
    prev = registered_secrets
    Thread.current[:gitsalin_redact_secrets] = (prev + secrets.compact).uniq
    yield
  ensure
    Thread.current[:gitsalin_redact_secrets] = prev
  end
end
