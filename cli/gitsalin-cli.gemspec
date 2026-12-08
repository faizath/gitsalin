require_relative "lib/gitsalin_cli/version"

Gem::Specification.new do |spec|
  spec.name = "gitsalin-cli"
  spec.version = GitsalinCli::VERSION
  spec.summary = "Command-line client for the gitsalin git mirroring API, built for scripts and coding agents"
  spec.homepage = "https://github.com/faizath/gitsalin"
  spec.authors = [ "gitsalin contributors" ]
  spec.required_ruby_version = ">= 3.2"
  spec.files = Dir["lib/**/*.rb", "exe/*"]
  spec.bindir = "exe"
  spec.executables = [ "gitsalin" ]
end
