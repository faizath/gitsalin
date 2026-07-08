# Per-repository advisory lock in KeyDB (PRD/04 §5). Serializes syncs for one repo so
# concurrent fetch/push never corrupt the shared bare cache. Only the holder can
# release it (compare-and-delete via Lua), and the TTL frees a dead worker's lock.
module Sync
  class Lock
    class NotAcquired < StandardError; end

    DEFAULT_TTL = 900 # seconds; watchdog renews for long syncs

    RELEASE_LUA = <<~LUA
      if redis.call("get", KEYS[1]) == ARGV[1] then
        return redis.call("del", KEYS[1])
      else
        return 0
      end
    LUA

    def initialize(repository_id, ttl: DEFAULT_TTL, redis: nil)
      @key = "lock:repo:#{repository_id}"
      @token = SecureRandom.uuid
      @ttl = ttl
      @redis = redis || Redis.new(url: Gitsalin.config.redis_url)
    end

    # Try to acquire; returns true/false (non-blocking).
    def acquire
      @redis.set(@key, @token, nx: true, ex: @ttl)
    end

    def release
      @redis.eval(RELEASE_LUA, keys: [@key], argv: [@token])
    rescue StandardError
      nil
    end

    def renew
      # extend TTL only if we still hold it
      @redis.eval(<<~LUA, keys: [@key], argv: [@token, @ttl.to_s])
        if redis.call("get", KEYS[1]) == ARGV[1] then
          return redis.call("expire", KEYS[1], ARGV[2])
        else
          return 0
        end
      LUA
    end

    # Run the block while holding the lock, with a background watchdog renewing the
    # TTL so a long sync never loses the lock mid-operation. Returns block value, or
    # raises NotAcquired if the lock is held elsewhere.
    def with
      raise NotAcquired unless acquire
      watchdog = start_watchdog
      begin
        yield
      ensure
        watchdog&.kill
        release
      end
    end

    private

    def start_watchdog
      interval = [@ttl / 3, 5].max
      Thread.new do
        loop do
          sleep(interval)
          renew
        end
      end
    end
  end
end
