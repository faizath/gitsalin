# Generate/derive SSH deploy keys via the system ssh-keygen (PRD/01 FR-023, PRD/06 §3).
# Returns the private key (stored encrypted), the public key (safe to display), and a
# SHA256 fingerprint (safe to display).
module SshKeygen
  class Error < StandardError; end

  module_function

  # => [private_key_pem, public_key, "SHA256:..."]
  def generate(comment: "gitsalin")
    Dir.mktmpdir("gitsalin-keygen") do |dir|
      File.chmod(0o700, dir)
      key = File.join(dir, "id_ed25519")
      run("ssh-keygen", "-t", "ed25519", "-N", "", "-C", comment, "-f", key)
      priv = File.read(key)
      pub = File.read("#{key}.pub").strip
      [priv, pub, fingerprint_of(pub, dir)]
    end
  end

  # Derive the public key + fingerprint from a pasted private key.
  def public_key_from_private(private_key)
    Dir.mktmpdir("gitsalin-keyimport") do |dir|
      File.chmod(0o700, dir)
      key = File.join(dir, "id")
      File.write(key, private_key.end_with?("\n") ? private_key : "#{private_key}\n")
      File.chmod(0o600, key)
      pub = run("ssh-keygen", "-y", "-f", key).strip
      [pub, fingerprint_of(pub, dir)]
    end
  end

  def fingerprint_of(public_key, dir)
    pubfile = File.join(dir, "fp.pub")
    File.write(pubfile, public_key)
    out = run("ssh-keygen", "-lf", pubfile)
    out[/SHA256:\S+/] || out.strip
  end

  def run(*args)
    require "open3"
    out, status = Open3.capture2e(*args)
    raise Error, out.strip unless status.success?
    out
  end
end
