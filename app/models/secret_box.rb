# Envelope encryption for secrets at rest (PRD/06 §2). Wraps Lockbox to produce a
# self-describing JSON envelope { ciphertext, key_id } so values can be rotated and
# identified. The master key comes only from the environment (see initializers/lockbox.rb).
module SecretBox
  class DecryptError < StandardError; end

  KEY_ID = "primary".freeze

  module_function

  # Returns an envelope Hash suitable for JSON storage in a CouchDB document.
  def encrypt(plaintext)
    ciphertext = lockbox.encrypt(plaintext.to_s)
    {
      "ciphertext" => Base64.strict_encode64(ciphertext),
      "key_id" => KEY_ID,
    }
  end

  # Accepts the envelope Hash and returns the plaintext String.
  def decrypt(envelope)
    raise DecryptError, "missing envelope" unless envelope.is_a?(Hash) && envelope["ciphertext"]
    ciphertext = Base64.strict_decode64(envelope["ciphertext"])
    lockbox.decrypt(ciphertext)
  rescue Lockbox::DecryptionError, ArgumentError => e
    raise DecryptError, e.message
  end

  def lockbox
    # Bare Lockbox.new needs the key passed explicitly (Lockbox.master_key is only
    # auto-used by Lockbox's model integration). Configured in initializers/lockbox.rb.
    key = Lockbox.master_key or raise DecryptError, "GITSALIN_MASTER_KEY not configured"
    @lockbox ||= Lockbox.new(key: key, encode: false)
  end
end
