# Base class for CouchDB-backed domain models (PRD/02 D1, PRD/03).
#
# A thin, ActiveModel-compatible persistence layer over Couch::Client. Each subclass
# declares its attributes and a couch `type`; documents carry `_id`, `_rev`, `type`,
# `schema_version`, and timestamps. Secret fields are stored as encrypted envelopes
# (PRD/06 §2) via `encrypts_secret`.
class CouchModel
  include ActiveModel::Model
  include ActiveModel::Validations

  SCHEMA_VERSION = 1

  attr_accessor :_id, :_rev, :created_at, :updated_at

  class << self
    # --- schema declaration -------------------------------------------------
    def couch_type(name = nil)
      @couch_type = name.to_s if name
      @couch_type ||= self.name.demodulize.underscore
    end

    def attribute_names
      @attribute_names ||= (superclass.respond_to?(:attribute_names) ? superclass.attribute_names.dup : [])
    end

    def attribute(*names)
      names.each do |n|
        attribute_names << n unless attribute_names.include?(n)
        attr_accessor n
      end
    end

    def secret_attributes
      @secret_attributes ||= []
    end

    # Declare a field whose value is encrypted at rest. The plaintext accessor
    # (e.g. `token`) is virtual; the stored document holds `token_envelope`.
    def encrypts_secret(*names)
      names.each do |n|
        secret_attributes << n unless secret_attributes.include?(n)
        attr_accessor n
        attribute "#{n}_envelope"
      end
    end

    def client
      Couch::Client.instance
    end

    # --- lookups ------------------------------------------------------------
    def find(id)
      doc = client.get(id)
      doc && from_doc(doc)
    end

    def find!(id)
      find(id) || raise(Couch::NotFound.new("#{couch_type} #{id} not found"))
    end

    # Mango query scoped to this type. Extra selector merged in.
    def where(selector = {}, **opts)
      full = { "type" => couch_type }.merge(stringify(selector))
      client.find(full, **opts).map { |d| from_doc(d) }
    end

    def all(**opts)
      where({}, **opts)
    end

    # Owner-scoped query — the core of multi-user isolation (PRD/03 §7).
    def for_owner(owner_id, selector = {}, **opts)
      where({ "owner_id" => owner_id }.merge(stringify(selector)), **opts)
    end

    def create(attrs = {})
      obj = new(attrs)
      obj.save
      obj
    end

    def from_doc(doc)
      obj = allocate
      obj.send(:load_from_doc, doc)
      obj
    end

    def stringify(hash)
      hash.transform_keys(&:to_s)
    end
  end

  # --- instance persistence -------------------------------------------------
  def new_record?
    _rev.nil?
  end

  def save
    return false unless valid?
    now = Time.now.utc.iso8601
    self._id ||= "#{self.class.couch_type}:#{SecureRandom.uuid}"
    self.created_at ||= now
    self.updated_at = now
    encrypt_secrets!
    saved = self.class.client.save(to_doc)
    self._rev = saved["_rev"]
    true
  end

  def save!
    save || raise(ActiveModel::ValidationError.new(self))
  end

  def update(attrs)
    attrs.each { |k, v| public_send("#{k}=", v) }
    save
  end

  def destroy
    return true if new_record?
    self.class.client.delete(_id, _rev)
  end

  # Serialize to a CouchDB document.
  def to_doc
    doc = {
      "_id" => _id,
      "type" => self.class.couch_type,
      "schema_version" => SCHEMA_VERSION,
      "created_at" => created_at,
      "updated_at" => updated_at,
    }
    doc["_rev"] = _rev if _rev
    self.class.attribute_names.each do |name|
      doc[name.to_s] = public_send(name)
    end
    doc
  end

  private

  # Populate this instance from a stored document, decrypting secrets.
  def load_from_doc(doc)
    @_id = doc["_id"]
    @_rev = doc["_rev"]
    @created_at = doc["created_at"]
    @updated_at = doc["updated_at"]
    self.class.attribute_names.each do |name|
      instance_variable_set("@#{name}", doc[name.to_s])
    end
    decrypt_secrets!
    self
  end

  # Encrypt each declared secret's plaintext into its *_envelope field.
  def encrypt_secrets!
    self.class.secret_attributes.each do |name|
      plaintext = public_send(name)
      next if plaintext.nil?
      public_send("#{name}_envelope=", SecretBox.encrypt(plaintext))
    end
  end

  # Decrypt each *_envelope back into the virtual plaintext accessor.
  def decrypt_secrets!
    self.class.secret_attributes.each do |name|
      envelope = public_send("#{name}_envelope")
      next if envelope.nil?
      public_send("#{name}=", SecretBox.decrypt(envelope))
    end
  rescue SecretBox::DecryptError
    # Leave plaintext nil if decryption fails (e.g. rotated key); never crash reads.
    nil
  end
end
