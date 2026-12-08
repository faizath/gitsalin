require "test_helper"

class CliTest < Minitest::Test
  include CliTestHelper

  # --- help and usage ---

  def test_help_json_describes_every_command
    with_api do
      result = run_cli("help", "--json")

      assert_equal 0, result.status
      schema = result.json
      assert_equal GitsalinCli::EXIT_CODES, schema["exit_codes"]
      commands = schema["commands"].to_h { |c| [ c["command"], c ] }
      assert_equal GitsalinCli::Commands::REGISTRY.keys.sort, commands.keys.sort
      assert(commands.values.all? { |c| c["summary"].to_s != "" && c["usage"].start_with?("gitsalin ") })
      assert_includes commands["sync trigger"]["options"].map { |o| o["flag"] }, "--wait"
      assert commands["repos delete"]["destructive"]
    end
  end

  def test_command_help_lists_options_and_examples
    with_api do
      result = run_cli("sync", "trigger", "--help")

      assert_equal 0, result.status
      assert_includes result.stdout, "Usage: gitsalin sync trigger <repository>"
      assert_includes result.stdout, "--timeout SECONDS"
      assert_includes result.stdout, "Examples:"
    end
  end

  def test_unknown_command_is_a_usage_error
    with_api do
      result = run_cli("repos", "lst")

      assert_equal 2, result.status
      assert_equal "usage", result.error["code"]
      assert_includes result.error.dig("details", "commands"), "repos list"
    end
  end

  def test_wrong_argument_count_and_missing_options_are_usage_errors
    with_api do
      assert_equal 2, run_cli("repos", "get", *auth).status
      result = run_cli("repos", "create", *auth)
      assert_equal 2, result.status
      assert_match(/--name/, result.error["error"])
      assert_empty @api.requests
    end
  end

  def test_destructive_commands_need_yes
    with_api do
      @api.on("DELETE", "/api/v1/repositories/repository%3A1", status: 204)

      refused = run_cli("repos", "delete", "repository:1", *auth)
      assert_equal 2, refused.status
      assert_empty @api.requests

      deleted = run_cli("repos", "delete", "repository:1", "--yes", *auth)
      assert_equal 0, deleted.status
      assert_equal({ "deleted" => true, "id" => "repository:1" }, deleted.json)
    end
  end

  # --- requests and output ---

  def test_repos_list_sends_the_key_and_query
    with_api do
      @api.on("GET", "/api/v1/repositories", body: { "repositories" => [ { "id" => "r1", "name" => "web" } ],
                                                     "has_more" => false })

      result = run_cli("repos", "list", "--query", "web", "--limit", "5", *auth)

      assert_equal 0, result.status
      assert_equal "web", result.json.dig("repositories", 0, "name")
      request = @api.requests.last
      assert_equal "Bearer gsk_test", request.headers["authorization"]
      assert_equal({ "q" => "web", "limit" => "5" }, request.query)
    end
  end

  def test_fields_keeps_only_the_named_keys_of_each_record
    with_api do
      @api.on("GET", "/api/v1/repositories", body: { "repositories" => [ { "id" => "r1", "name" => "web", "health" => "ok" } ],
                                                     "has_more" => false })

      result = run_cli("repos", "list", "--fields", "id,name", *auth)

      assert_equal({ "repositories" => [ { "id" => "r1", "name" => "web" } ], "has_more" => false }, result.json)
    end
  end

  def test_fields_on_a_single_record_keeps_its_keys
    with_api do
      @api.on("GET", "/api/v1/repositories/r1/jobs/j1", body: { "id" => "j1", "status" => "success",
                                                               "finished" => true, "destinations" => [] })

      result = run_cli("jobs", "get", "r1", "j1", "--fields", "status,finished", *auth)

      assert_equal({ "status" => "success", "finished" => true }, result.json)
    end
  end

  def test_human_prints_a_table
    with_api do
      @api.on("GET", "/api/v1/credentials", body: [ { "id" => "c1", "name" => "gitlab" } ])

      result = run_cli("credentials", "list", "--human", *auth)

      assert_equal "ID  NAME\nc1  gitlab\n", result.stdout
    end
  end

  def test_api_errors_map_to_exit_codes
    with_api do
      { 401 => [ 3, "auth" ], 404 => [ 4, "not_found" ], 422 => [ 5, "validation" ], 500 => [ 6, "server" ] }.each do |http, (code, name)|
        @api.on("GET", "/api/v1/repositories/x", status: http, body: { "error" => "nope #{http}" })

        result = run_cli("repos", "get", "x", *auth)

        assert_equal code, result.status, "HTTP #{http}"
        assert_equal({ "error" => "nope #{http}", "code" => name, "details" => { "http_status" => http } }, result.error)
        assert_empty result.stdout
      end
    end
  end

  def test_unreachable_server_is_a_server_error
    with_api do
      result = run_cli("whoami", "--url", "http://127.0.0.1:1", "--api-key", "gsk_test")

      assert_equal 6, result.status
      assert_match(/could not reach/, result.error["error"])
    end
  end

  # --- sync trigger --wait ---

  def test_sync_trigger_waits_until_the_job_finishes
    with_api do
      @api.on("POST", "/api/v1/repositories/r1/sync", status: 201, body: { "id" => "job1", "status" => "queued" })
      @api.sequence("GET", "/api/v1/repositories/r1/jobs/job1", [
        [ 200, { "id" => "job1", "status" => "running", "finished" => false } ],
        [ 200, { "id" => "job1", "status" => "success", "finished" => true } ]
      ])
      sleeps = []

      result = run_cli("sync", "trigger", "r1", "--wait", "--destination", "d1", *auth, sleeper: ->(s) { sleeps << s })

      assert_equal 0, result.status
      assert_equal "success", result.json["status"]
      assert_equal [ 3 ], sleeps
      assert_equal({ "target_remote_ids" => [ "d1" ] }, @api.requests.first.json)
    end
  end

  def test_sync_trigger_exits_7_when_the_sync_fails
    with_api do
      @api.on("POST", "/api/v1/repositories/r1/sync", status: 201, body: { "id" => "job1" })
      @api.on("GET", "/api/v1/repositories/r1/jobs/job1", body: { "id" => "job1", "status" => "partial", "finished" => true })

      result = run_cli("sync", "trigger", "r1", "--wait", *auth)

      assert_equal 7, result.status
      assert_equal "partial", result.json["status"]
    end
  end

  def test_sync_trigger_times_out
    with_api do
      @api.on("POST", "/api/v1/repositories/r1/sync", status: 201, body: { "id" => "job1" })
      @api.on("GET", "/api/v1/repositories/r1/jobs/job1", body: { "id" => "job1", "status" => "running", "finished" => false })
      now = 0
      clock = -> { now }

      result = run_cli("sync", "trigger", "r1", "--wait", "--timeout", "10", *auth,
                       clock: clock, sleeper: ->(s) { now += s })

      assert_equal 7, result.status
      assert_equal "sync_failed", result.error["code"]
      assert_equal "running", result.error.dig("details", "status")
    end
  end

  # --- secrets and config ---

  def test_credentials_create_reads_the_secret_from_a_file
    with_api do
      @api.on("POST", "/api/v1/credentials", status: 201, body: { "id" => "c1" })
      key = File.join(@home, "id_ed25519")
      File.write(key, "-----BEGIN KEY-----\nabc\n-----END KEY-----\n")

      result = run_cli("credentials", "create", "--name", "deploy", "--type", "ssh", "--secret-file", key, *auth)

      assert_equal 0, result.status
      assert_equal({ "name" => "deploy", "auth_type" => "ssh", "private_key" => File.read(key) }, @api.requests.last.json)
    end
  end

  def test_credentials_create_reads_a_token_from_stdin
    with_api do
      @api.on("POST", "/api/v1/credentials", status: 201, body: { "id" => "c1" })

      run_cli("credentials", "create", "--name", "gl", "--type", "pat", "--secret-stdin", *auth, stdin: "glpat-123\n")

      assert_equal "glpat-123", @api.requests.last.json["token"]
    end
  end

  def test_login_saves_a_private_config_used_by_later_commands
    with_api do
      @api.on("GET", "/api/v1/me", body: { "user" => { "email" => "a@example.com" }, "api_key" => {} })

      login = run_cli("login", "--url", @api.url, "--api-key-stdin", stdin: "gsk_saved\n")
      assert_equal 0, login.status
      assert_equal "a@example.com", login.json.dig("user", "email")
      refute_includes login.stdout, "gsk_saved"
      path = File.join(@home, "config.json")
      assert_equal 0o600, File.stat(path).mode & 0o777

      run_cli("whoami")
      assert_equal "Bearer gsk_saved", @api.requests.last.headers["authorization"]

      run_cli("whoami", env: { "GITSALIN_API_KEY" => "gsk_env" })
      assert_equal "Bearer gsk_env", @api.requests.last.headers["authorization"]

      run_cli("whoami", "--api-key", "gsk_flag", env: { "GITSALIN_API_KEY" => "gsk_env" })
      assert_equal "Bearer gsk_flag", @api.requests.last.headers["authorization"]
    end
  end

  def test_a_rejected_login_saves_nothing
    with_api do
      @api.on("GET", "/api/v1/me", status: 401, body: { "error" => "Invalid or missing API key" })

      result = run_cli("login", "--url", @api.url, "--api-key", "gsk_bad")

      assert_equal 3, result.status
      refute File.exist?(File.join(@home, "config.json"))
    end
  end
end
