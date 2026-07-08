namespace :gitsalin do
  desc "Create the CouchDB database and Mango indexes (idempotent) — PRD/07 §6"
  task bootstrap: :environment do
    puts "[gitsalin] bootstrapping CouchDB (#{Gitsalin.config.couch_url}/#{Gitsalin.config.couch_database})"
    Couch::Schema.ensure!
    puts "[gitsalin] database + indexes ready"
  end
end
