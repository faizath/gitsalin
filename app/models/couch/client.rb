# Low-level CouchDB HTTP client (PRD/02 D1). A thin, well-tested wrapper over the
# CouchDB REST/Mango API using Faraday. Higher-level persistence (CouchModel and
# the per-type repositories) builds on this.
module Couch
  class Error < StandardError
    attr_reader :status, :body
    def initialize(message, status: nil, body: nil)
      super(message)
      @status = status
      @body = body
    end
  end

  # Raised on optimistic-concurrency (_rev) conflicts so callers can retry.
  class Conflict < Error; end
  class NotFound < Error; end

  class Client
    def self.instance
      @instance ||= new
    end

    def initialize(
      url: Gitsalin.config.couch_url,
      database: Gitsalin.config.couch_database,
      user: Gitsalin.config.couch_user,
      password: Gitsalin.config.couch_password
    )
      @url = url
      @database = database
      @user = user
      @password = password
    end

    attr_reader :database

    def connection
      @connection ||= Faraday.new(url: @url) do |f|
        f.request :authorization, :basic, @user, @password if @user
        f.request :json
        f.response :json, content_type: /\bjson$/
        f.adapter Faraday.default_adapter
      end
    end

    # Liveness of the CouchDB node (PRD/07 §5, used by /readyz).
    def up?
      resp = connection.get("/_up")
      resp.success? && resp.body.is_a?(Hash) && resp.body["status"] == "ok"
    rescue Faraday::Error
      false
    end

    # Create the application database if absent (idempotent bootstrap, PRD/07 §6).
    def ensure_database!
      resp = connection.put("/#{@database}")
      return true if resp.success?
      return true if resp.status == 412 # already exists
      raise Error.new("failed to create database #{@database}", status: resp.status, body: resp.body)
    end

    # Fetch a document by id. Returns nil when missing.
    def get(id)
      resp = connection.get(doc_path(id))
      return resp.body if resp.success?
      return nil if resp.status == 404
      raise Error.new("GET #{id} failed", status: resp.status, body: resp.body)
    end

    # Insert or update a document (must include _id; _rev when updating).
    def save(doc)
      id = doc["_id"] or raise ArgumentError, "document requires _id"
      resp = connection.put(doc_path(id), doc)
      return doc.merge("_rev" => resp.body["rev"]) if resp.success?
      raise Conflict.new("conflict saving #{id}", status: resp.status, body: resp.body) if resp.status == 409
      raise Error.new("save #{id} failed", status: resp.status, body: resp.body)
    end

    # Delete a document by id + rev.
    def delete(id, rev)
      resp = connection.delete(doc_path(id), { rev: rev })
      return true if resp.success?
      return true if resp.status == 404
      raise Conflict.new("conflict deleting #{id}", status: resp.status, body: resp.body) if resp.status == 409
      raise Error.new("delete #{id} failed", status: resp.status, body: resp.body)
    end

    # Mango query (_find). Returns the array of docs.
    def find(selector, fields: nil, sort: nil, limit: nil, skip: nil, use_index: nil)
      body = { selector: selector }
      body[:fields] = fields if fields
      body[:sort] = sort if sort
      body[:limit] = limit if limit
      body[:skip] = skip if skip
      body[:use_index] = use_index if use_index
      resp = connection.post("/#{@database}/_find", body)
      raise Error.new("_find failed", status: resp.status, body: resp.body) unless resp.success?
      resp.body.fetch("docs", [])
    end

    # Create a Mango index (idempotent).
    def ensure_index(fields:, name:, partial_filter_selector: nil)
      index = { fields: fields }
      body = { index: index, name: name, type: "json" }
      body[:index][:partial_filter_selector] = partial_filter_selector if partial_filter_selector
      resp = connection.post("/#{@database}/_index", body)
      raise Error.new("ensure_index #{name} failed", status: resp.status, body: resp.body) unless resp.success?
      resp.body
    end

    private

    def doc_path(id)
      "/#{@database}/#{ERB::Util.url_encode(id)}"
    end
  end
end
