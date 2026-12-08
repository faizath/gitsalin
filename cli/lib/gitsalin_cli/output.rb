require "json"

module GitsalinCli
  # Renders command results: compact JSON by default, tables with --human, and
  # --fields to keep only some keys.
  class Output
    MAX_CELL = 60

    def initialize(human: false, fields: nil)
      @human = human
      @fields = fields
    end

    def render(data)
      data = select_fields(data)
      @human ? human(data) : JSON.generate(data)
    end

    def render_error(error)
      @human ? "error (#{error.code}): #{error.message}" : JSON.generate(error.to_h)
    end

    private

    # Applies to the records: a top-level array, the one array of objects inside a
    # paged response ("repositories", "destinations", ...), or else the object itself.
    def select_fields(data)
      return data unless @fields

      if records?(data)
        data.map { |row| row.slice(*@fields) }
      elsif data.is_a?(Hash) && (key = list_key(data))
        data.merge(key => data[key].map { |row| row.slice(*@fields) })
      elsif data.is_a?(Hash)
        data.slice(*@fields)
      else
        data
      end
    end

    def human(data)
      if records?(data)
        table(data)
      elsif data.is_a?(Hash) && (key = list_key(data))
        rest = data.reject { |k, _| k == key }
        [ table(data[key]), *rest.map { |k, v| "#{k}: #{cell(v)}" } ].join("\n")
      elsif data.is_a?(Hash)
        width = data.keys.map { |k| k.to_s.length }.max.to_i
        data.map { |k, v| "#{k.to_s.ljust(width)}  #{cell(v)}" }.join("\n")
      else
        data.to_s
      end
    end

    def table(rows)
      return "(none)" if rows.empty?

      columns = rows.flat_map(&:keys).uniq
      cells = rows.map { |row| columns.map { |c| cell(row[c]) } }
      widths = columns.each_with_index.map { |c, i| ([ c.to_s ] + cells.map { |r| r[i] }).map(&:length).max }
      lines = [ columns.each_with_index.map { |c, i| c.to_s.upcase.ljust(widths[i]) }.join("  ") ]
      lines.concat(cells.map { |r| r.each_with_index.map { |v, i| v.ljust(widths[i]) }.join("  ") })
      lines.map(&:rstrip).join("\n")
    end

    def cell(value)
      text = value.is_a?(String) ? value : JSON.generate(value)
      text = text.tr("\n", " ")
      text.length > MAX_CELL ? "#{text[0, MAX_CELL - 1]}…" : text
    end

    def records?(data)
      data.is_a?(Array) && data.all? { |row| row.is_a?(Hash) }
    end

    # A record (it has an "id") is never a list wrapper, even when it holds a list.
    def list_key(hash)
      return nil if hash.key?("id")

      keys = hash.keys.select { |k| records?(hash[k]) }
      keys.first if keys.size == 1
    end
  end
end
