module GitsalinCli
  # Every command, keyed by its words ("repos list").
  module Commands
    REGISTRY = {}

    def self.define(path, summary)
      command = Command.new(path, summary)
      yield command
      REGISTRY[path] = command
    end

    def self.all
      REGISTRY.values
    end

    def self.seg(value)
      Client.segment(value)
    end

    def self.repo_path(id)
      "/api/v1/repositories/#{seg(id)}"
    end

    SYNC_MODE_HELP = "additive (default) never deletes destination refs; exact force-pushes and deletes " \
                     "destination branches/tags missing from the source".freeze

    def self.sync_mode_options(command)
      command.option :sync_mode, "--sync-mode MODE", SYNC_MODE_HELP, type: :enum, values: %w[additive exact]
      command.option :confirm_name, "--confirm-name NAME", "Repository name, required to turn exact mode on"
    end

    # --- session ---

    define "login", "Verify an API key and save it with the server URL" do |c|
      c.description = "Checks the key against the server, then writes the URL and key to the config file " \
                      "(mode 0600). Later commands use them unless --url/--api-key or " \
                      "GITSALIN_URL/GITSALIN_API_KEY override them."
      c.option :api_key_stdin, "--api-key-stdin", "Read the API key from stdin instead of --api-key", type: :boolean
      c.example "gitsalin login --url https://gitsalin.example.com --api-key gsk_..."
      c.example "printf %s \"$KEY\" | gitsalin login --url https://gitsalin.example.com --api-key-stdin"
      c.run do |ctx|
        key = ctx.opts[:api_key_stdin] ? ctx.stdin.read.strip : ctx.config.api_key
        me = Client.new(url: ctx.config.url, api_key: key).get("/api/v1/me")
        ctx.config.save(url: ctx.config.url, api_key: key)
        { "user" => me["user"], "url" => ctx.config.url, "config_path" => ctx.config.path }
      end
    end

    define "whoami", "Show the user and API key in use" do |c|
      c.example "gitsalin whoami"
      c.run { |ctx| ctx.client.get("/api/v1/me") }
    end

    define "version", "Show the CLI version" do |c|
      c.run { |_ctx| { "version" => VERSION } }
    end

    # --- repositories ---

    define "repos list", "List repositories, newest first" do |c|
      c.option :query, "--query TEXT", "Match repository name, or source/destination name or URL"
      c.option :limit, "--limit N", "Max results (default 25, max 100)", type: :integer
      c.option :skip, "--skip N", "Results to skip (default 0)", type: :integer
      c.example "gitsalin repos list --query web --fields id,name,health"
      c.run do |ctx|
        ctx.client.get("/api/v1/repositories", q: ctx.opts[:query], limit: ctx.opts[:limit], skip: ctx.opts[:skip])
      end
    end

    define "repos get", "Show one repository" do |c|
      c.arg "repository", "Repository id"
      c.example "gitsalin repos get repository:1234"
      c.run { |ctx| ctx.client.get(repo_path(ctx.args["repository"])) }
    end

    define "repos create", "Create a repository without remotes (see `sync create` for source + destination)" do |c|
      c.option :name, "--name NAME", "Repository name", required: true
      c.option :description, "--description TEXT", "Description"
      c.option :signed_webhook, "--[no-]signed-webhook", "Require a signed webhook (default on)", type: :boolean
      sync_mode_options(c)
      c.example "gitsalin repos create --name web"
      c.run do |ctx|
        o = ctx.opts
        ctx.client.post("/api/v1/repositories", name: o[:name], description: o[:description],
                                                webhook_signature_required: o[:signed_webhook],
                                                sync_mode: o[:sync_mode], confirm_name: o[:confirm_name])
      end
    end

    define "repos update", "Change a repository's name, description, webhook signing, or sync mode" do |c|
      c.arg "repository", "Repository id"
      c.option :name, "--name NAME", "New name"
      c.option :description, "--description TEXT", "New description"
      c.option :signed_webhook, "--[no-]signed-webhook", "Require a signed webhook", type: :boolean
      sync_mode_options(c)
      c.example "gitsalin repos update repository:1234 --sync-mode exact --confirm-name web"
      c.run do |ctx|
        o = ctx.opts
        ctx.client.patch(repo_path(ctx.args["repository"]),
                         name: o[:name], description: o[:description], webhook_signature_required: o[:signed_webhook],
                         sync_mode: o[:sync_mode], confirm_name: o[:confirm_name])
      end
    end

    define "repos delete", "Delete a repository from gitsalin (never touches the git hosts)" do |c|
      c.arg "repository", "Repository id"
      c.confirm!
      c.example "gitsalin repos delete repository:1234 --yes"
      c.run do |ctx|
        ctx.client.delete(repo_path(ctx.args["repository"]))
        { "deleted" => true, "id" => ctx.args["repository"] }
      end
    end

    # --- destinations ---

    define "destinations list", "List a repository's destinations (mirrors)" do |c|
      c.arg "repository", "Repository id"
      c.example "gitsalin destinations list repository:1234 --fields id,name,last_status"
      c.run { |ctx| ctx.client.get("#{repo_path(ctx.args['repository'])}/destinations") }
    end

    define "destinations get", "Show one destination" do |c|
      c.arg "repository", "Repository id"
      c.arg "destination", "Destination (remote) id"
      c.run do |ctx|
        ctx.client.get("#{repo_path(ctx.args['repository'])}/destinations/#{seg(ctx.args['destination'])}")
      end
    end

    define "destinations add", "Add a destination to a repository" do |c|
      c.arg "repository", "Repository id"
      c.option :git_url, "--git-url URL", "Destination git URL", required: true
      c.option :name, "--name NAME", "Destination name (default \"destination\")"
      c.option :credential, "--credential ID", "Credential id used to push"
      c.example "gitsalin destinations add repository:1234 --git-url https://gitlab.com/acme/web.git --credential credential:99"
      c.run do |ctx|
        ctx.client.post("#{repo_path(ctx.args['repository'])}/destinations",
                        url: ctx.opts[:git_url], name: ctx.opts[:name], credential_id: ctx.opts[:credential])
      end
    end

    define "destinations remove", "Stop mirroring to a destination (the remote repository is not deleted)" do |c|
      c.arg "repository", "Repository id"
      c.arg "destination", "Destination (remote) id"
      c.confirm!
      c.run do |ctx|
        ctx.client.delete("#{repo_path(ctx.args['repository'])}/destinations/#{seg(ctx.args['destination'])}")
        { "deleted" => true, "id" => ctx.args["destination"] }
      end
    end

    define "destinations unsynced", "List mirrors whose last sync never ran or failed, across all repositories" do |c|
      c.description = "Reflects the last sync attempt, not live drift."
      c.option :status, "--status LIST", "Comma-separated subset of never,failed (default both)"
      c.option :limit, "--limit N", "Max results (default 25, max 100)", type: :integer
      c.option :skip, "--skip N", "Results to skip (default 0)", type: :integer
      c.example "gitsalin destinations unsynced --status failed --human"
      c.run do |ctx|
        ctx.client.get("/api/v1/destinations/unsynced",
                       status: ctx.opts[:status], limit: ctx.opts[:limit], skip: ctx.opts[:skip])
      end
    end

    # --- syncs and jobs ---

    define "sync create", "Create a repository with its source and first destination" do |c|
      c.description = "Prints the webhook URL and secret to configure on the source host; the secret is shown only here."
      c.option :name, "--name NAME", "Repository name", required: true
      c.option :source_url, "--source-url URL", "Git URL to mirror from", required: true
      c.option :destination_url, "--destination-url URL", "Git URL to mirror to", required: true
      c.option :destination_name, "--destination-name NAME", "Destination name (default \"destination\")"
      c.option :source_credential, "--source-credential ID", "Credential id for the source"
      c.option :destination_credential, "--destination-credential ID", "Credential id for the destination"
      c.option :description, "--description TEXT", "Description"
      c.option :signed_webhook, "--[no-]signed-webhook", "Require a signed webhook (default on)", type: :boolean
      sync_mode_options(c)
      c.example "gitsalin sync create --name web --source-url https://github.com/acme/web.git " \
                "--destination-url https://gitlab.com/acme/web.git --destination-credential credential:99"
      c.run do |ctx|
        o = ctx.opts
        ctx.client.post("/api/v1/repository_syncs",
                        name: o[:name], description: o[:description], webhook_signature_required: o[:signed_webhook],
                        source_url: o[:source_url], source_credential_id: o[:source_credential],
                        destination_url: o[:destination_url], destination_name: o[:destination_name],
                        destination_credential_id: o[:destination_credential],
                        sync_mode: o[:sync_mode], confirm_name: o[:confirm_name])
      end
    end

    define "sync trigger", "Queue a sync now, optionally waiting for it to finish" do |c|
      c.description = "With --wait, polls the job until it finishes and prints the final job. Exits 7 when " \
                      "the sync did not fully succeed or --timeout passes first."
      c.arg "repository", "Repository id"
      c.option :destinations, "--destination ID", "Only sync this destination (repeatable)", type: :list
      c.option :wait, "--wait", "Wait for the sync to finish", type: :boolean
      c.option :timeout, "--timeout SECONDS", "Give up waiting after this long (default 600)", type: :integer
      c.option :interval, "--interval SECONDS", "Seconds between status checks (default 3)", type: :integer
      c.example "gitsalin sync trigger repository:1234 --wait --timeout 300"
      c.run { |ctx| trigger_sync(ctx) }
    end

    define "jobs list", "List a repository's recent sync runs, newest first" do |c|
      c.arg "repository", "Repository id"
      c.option :limit, "--limit N", "Max results (default 25, max 100)", type: :integer
      c.example "gitsalin jobs list repository:1234 --limit 5 --fields id,status,finished_at"
      c.run { |ctx| ctx.client.get("#{repo_path(ctx.args['repository'])}/jobs", limit: ctx.opts[:limit]) }
    end

    define "jobs get", "Show one sync run with per-destination results" do |c|
      c.arg "repository", "Repository id"
      c.arg "job", "Sync job id"
      c.run { |ctx| ctx.client.get("#{repo_path(ctx.args['repository'])}/jobs/#{seg(ctx.args['job'])}") }
    end

    define "jobs logs", "Show the redacted log of one sync run" do |c|
      c.arg "repository", "Repository id"
      c.arg "job", "Sync job id"
      c.example "gitsalin jobs logs repository:1234 sync_job:0001-ab12 --human"
      c.run { |ctx| ctx.client.get("#{repo_path(ctx.args['repository'])}/jobs/#{seg(ctx.args['job'])}/logs") }
    end

    def self.trigger_sync(ctx)
      path = repo_path(ctx.args["repository"])
      job = ctx.client.post("#{path}/sync", target_remote_ids: ctx.opts[:destinations])
      return job unless ctx.opts[:wait]

      deadline = ctx.now + (ctx.opts[:timeout] || 600)
      loop do
        job = ctx.client.get("#{path}/jobs/#{seg(job['id'])}")
        break if job["finished"]
        if ctx.now >= deadline
          raise Error.new("timed out waiting for sync job #{job['id']} (status #{job['status']})",
                          code: "sync_failed", details: job)
        end
        ctx.sleep(ctx.opts[:interval] || 3)
      end
      ctx.exit_status = EXIT_CODES["sync_failed"] unless job["status"] == "success"
      job
    end

    # --- credentials ---

    def self.secret_options(command, label)
      command.option :secret_file, "--secret-file PATH", "Read the #{label} from this file"
      command.option :secret_stdin, "--secret-stdin", "Read the #{label} from stdin", type: :boolean
    end

    # Secrets never come from argv, where they would land in shell history and `ps`.
    def self.read_secret(ctx, keep_newline: false)
      text =
        if ctx.opts[:secret_file]
          File.read(ctx.opts[:secret_file])
        elsif ctx.opts[:secret_stdin]
          ctx.stdin.read
        end
      return nil if text.nil?

      keep_newline ? text : text.strip
    rescue SystemCallError => e
      raise UsageError, "cannot read secret file: #{e.message}"
    end

    define "credentials list", "List your credentials (secrets are never included)" do |c|
      c.run { |ctx| ctx.client.get("/api/v1/credentials") }
    end

    define "credentials get", "Show one credential (secret never included)" do |c|
      c.arg "credential", "Credential id"
      c.run { |ctx| ctx.client.get("/api/v1/credentials/#{seg(ctx.args['credential'])}") }
    end

    define "credentials create", "Store a PAT or SSH private key" do |c|
      c.option :name, "--name NAME", "Credential name", required: true
      c.option :type, "--type TYPE", "Credential type", type: :enum, values: %w[pat ssh], required: true
      c.option :username, "--username NAME", "Username for PAT auth"
      secret_options(c, "token or SSH private key")
      c.example "gitsalin credentials create --name gitlab --type pat --secret-file ~/.gitlab-token"
      c.example "gitsalin credentials create --name deploy --type ssh --secret-file ~/.ssh/id_ed25519"
      c.run do |ctx|
        ssh = ctx.opts[:type] == "ssh"
        secret = read_secret(ctx, keep_newline: ssh)
        raise UsageError, "pass --secret-file or --secret-stdin" if secret.nil? || secret.strip.empty?

        ctx.client.post("/api/v1/credentials", name: ctx.opts[:name], auth_type: ctx.opts[:type],
                                               username: ctx.opts[:username],
                                               (ssh ? :private_key : :token) => secret)
      end
    end

    define "credentials update", "Rename a credential, change its username, or replace its secret" do |c|
      c.arg "credential", "Credential id"
      c.option :name, "--name NAME", "New name"
      c.option :username, "--username NAME", "New username"
      secret_options(c, "new token or SSH private key")
      c.run do |ctx|
        path = "/api/v1/credentials/#{seg(ctx.args['credential'])}"
        body = { name: ctx.opts[:name], username: ctx.opts[:username] }
        if ctx.opts[:secret_file] || ctx.opts[:secret_stdin]
          ssh = ctx.client.get(path)["auth_type"] == "ssh"
          body[ssh ? :private_key : :token] = read_secret(ctx, keep_newline: ssh)
        end
        ctx.client.patch(path, body)
      end
    end

    define "credentials delete", "Delete a credential (refused while a remote uses it)" do |c|
      c.arg "credential", "Credential id"
      c.confirm!
      c.run do |ctx|
        ctx.client.delete("/api/v1/credentials/#{seg(ctx.args['credential'])}")
        { "deleted" => true, "id" => ctx.args["credential"] }
      end
    end

    # --- users (admin keys only) ---

    define "users list", "List users (admin key required)" do |c|
      c.run { |ctx| ctx.client.get("/api/v1/users") }
    end

    define "users get", "Show one user (admin key required)" do |c|
      c.arg "user", "User id"
      c.run { |ctx| ctx.client.get("/api/v1/users/#{seg(ctx.args['user'])}") }
    end

    define "users create", "Create a user (admin key required)" do |c|
      c.option :email, "--email EMAIL", "Email address", required: true
      c.option :role, "--role ROLE", "Role (default user)", type: :enum, values: %w[user admin]
      secret_options(c, "password")
      c.example "gitsalin users create --email dev@example.com --secret-file ./password.txt"
      c.run do |ctx|
        password = read_secret(ctx)
        raise UsageError, "pass the password with --secret-file or --secret-stdin" if password.to_s.empty?

        ctx.client.post("/api/v1/users", email: ctx.opts[:email], role: ctx.opts[:role], password: password)
      end
    end

    define "users update", "Change a user's role or status (admin key required)" do |c|
      c.arg "user", "User id"
      c.option :role, "--role ROLE", "New role", type: :enum, values: %w[user admin]
      c.option :status, "--status STATUS", "New status", type: :enum, values: %w[active disabled]
      c.run do |ctx|
        ctx.client.patch("/api/v1/users/#{seg(ctx.args['user'])}", role: ctx.opts[:role], status: ctx.opts[:status])
      end
    end

    define "users delete", "Delete a user and everything they own (admin key required)" do |c|
      c.arg "user", "User id"
      c.confirm!
      c.run do |ctx|
        ctx.client.delete("/api/v1/users/#{seg(ctx.args['user'])}")
        { "deleted" => true, "id" => ctx.args["user"] }
      end
    end
  end
end
