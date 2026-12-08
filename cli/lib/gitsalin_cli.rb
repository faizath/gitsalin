# Command-line client for the gitsalin /api/v1 HTTP API. Standard library only, so it
# runs anywhere Ruby does, without the Rails app.
require_relative "gitsalin_cli/version"
require_relative "gitsalin_cli/errors"
require_relative "gitsalin_cli/config"
require_relative "gitsalin_cli/client"
require_relative "gitsalin_cli/output"
require_relative "gitsalin_cli/command"
require_relative "gitsalin_cli/commands"
require_relative "gitsalin_cli/runner"
