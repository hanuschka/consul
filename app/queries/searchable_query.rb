class SearchableQuery < ApplicationQuery
  MAX_WORDS = 10
  MIN_WORD_PART_LENGTH = 3
  MIN_TYPO_LENGTH = 4
  EXACT_MATCH_RANK = 2
  TITLE_WEIGHT = "A".freeze
  EDGE_PUNCTUATION = /\A[[:punct:]]+|[[:punct:]]+\z/
  TSQUERY_SPECIAL_CHARACTERS = "'?\\:".freeze

  SearchWord = Struct.new(:typed, :normalized, :stop_word, :stem)

  def initialize(scope, terms)
    @scope = scope
    @terms = terms
  end

  def call
    return scope.none if constraining_words.empty?

    scope
      .joins("INNER JOIN (#{ranked_matches_sql}) AS #{rank_alias} ON #{primary_key} = #{rank_alias}.pg_search_id")
      .order(Arel.sql("#{rank_alias}.title_matches DESC"))
      .order(Arel.sql("#{rank_alias}.rank DESC, #{order_within_rank}"))
  end

  private

    attr_reader :scope, :terms

    def model
      scope.klass
    end

    def connection
      model.connection
    end

    def typed_words
      terms
        .to_s
        .split
        .map { |word| word.gsub(EDGE_PUNCTUATION, "") }
        .compact_blank
        .uniq
        .first(MAX_WORDS)
    end

    def words
      @words ||= build_words(typed_words)
    end

    def build_words(words_as_typed)
      return [] if words_as_typed.empty?

      columns = words_as_typed.flat_map do |word|
        ["lower(unaccent(#{quote(word)}))", "numnode(#{tsquery(word)})", lexemes_sql(word)]
      end
      normalization = connection.select_rows("SELECT #{columns.join(", ")}").first

      words_as_typed.each_with_index.map do |word, index|
        normalized_word, tsquery_node_count, lexemes = normalization[index * 3, 3]
        stem = lexemes if lexemes.to_s.split.one?

        SearchWord.new(word, normalized_word, tsquery_node_count.to_i.zero?, stem)
      end
    end

    def lexemes_sql(word)
      "array_to_string(tsvector_to_array(to_tsvector(#{dictionary}, unaccent(#{quote(word)}))), ' ')"
    end

    def constraining_words
      words.select { |word| word_part?(word) || !word.stop_word }
    end

    def word_part?(word)
      word.normalized.length >= MIN_WORD_PART_LENGTH
    end

    def ranked_matches_sql
      model
        .unscoped
        .select("#{primary_key} AS pg_search_id", "#{rank_sql} AS rank",
                "#{title_matches_sql} AS title_matches")
        .where("(#{full_query_condition}) OR (#{every_word_condition})")
        .to_sql
    end

    def full_query_condition
      "#{tsv} @@ (#{full_tsquery})"
    end

    def full_tsquery
      words.map { |word| tsquery(word.typed) }.join(" && ")
    end

    def every_word_condition
      constraining_words.map { |word| word_condition(word) }.join(" AND ")
    end

    def word_condition(word)
      tsv_condition = "#{tsv} @@ #{tsquery(word.typed)}"
      return tsv_condition if !word_part?(word)

      conditions = [
        tsv_condition,
        "#{search_text} LIKE #{quote("%#{escape_like(word.normalized)}%")}"
      ]

      if word.normalized.length >= MIN_TYPO_LENGTH
        conditions << "#{quote(word.normalized)} <<% #{search_text}"
      end

      "(#{conditions.join(" OR ")})"
    end

    def rank_sql
      <<~SQL.squish
        COALESCE(
          CASE
            WHEN #{full_query_condition}
              THEN #{EXACT_MATCH_RANK} + ts_rank(#{tsv}, (#{full_tsquery}), 0)
            WHEN #{whole_words_condition} THEN #{EXACT_MATCH_RANK}
            ELSE #{average_similarity_sql}
          END,
          0
        )
      SQL
    end

    def title_matches_sql
      title_words = constraining_words.reject(&:stop_word)

      title_words.map { |word| "(#{title_condition(word)})::int" }.join(" + ").presence || "0"
    end

    def title_condition(word)
      whole_word_condition = "COALESCE(#{tsv} @@ #{tsquery(word.typed, weight: TITLE_WEIGHT)}, FALSE)"
      return whole_word_condition if !word_part?(word)

      "#{whole_word_condition} OR EXISTS (SELECT 1 FROM unnest(#{tsv}) AS entry " \
        "WHERE #{quote(TITLE_WEIGHT)} = ANY(entry.weights) AND (#{title_part_conditions(word).join(" OR ")}))"
    end

    def title_part_conditions(word)
      parts = [word.normalized, word.stem].compact.uniq.select { |part| part.length >= MIN_WORD_PART_LENGTH }
      conditions = parts.map { |part| "entry.lexeme LIKE #{quote("%#{escape_like(part)}%")}" }

      if word.normalized.length >= MIN_TYPO_LENGTH
        conditions << "#{quote(word.normalized)} <<% entry.lexeme"
      end

      conditions
    end

    def whole_words_condition
      words
        .map { |word| "#{search_text} ~ #{quote("\\m#{Regexp.escape(word.normalized)}\\M")}" }
        .join(" AND ")
    end

    def average_similarity_sql
      similarities = words.map { |word| "word_similarity(#{quote(word.normalized)}, #{search_text})" }

      "(#{similarities.join(" + ")}) / #{words.size}"
    end

    def tsquery(word, weight: nil)
      "to_tsquery(#{dictionary}, ''' ' || #{tsquery_term(word)} || ' ''' || ':*#{weight}')"
    end

    def tsquery_term(word)
      special_characters = quote(TSQUERY_SPECIAL_CHARACTERS)
      spaces = quote(" " * TSQUERY_SPECIAL_CHARACTERS.length)

      "translate(unaccent(#{quote(word)}), #{special_characters}, #{spaces})"
    end

    def order_within_rank
      if model.column_names.include?("cached_votes_up")
        "#{model.quoted_table_name}.cached_votes_up DESC"
      else
        "#{primary_key} ASC"
      end
    end

    def rank_alias
      "#{model.table_name.tr(".", "_")}_search_ranks"
    end

    def primary_key
      "#{model.quoted_table_name}.#{connection.quote_column_name(model.primary_key)}"
    end

    def tsv
      "#{model.quoted_table_name}.tsv"
    end

    def search_text
      "#{model.quoted_table_name}.search_text"
    end

    def dictionary
      quote(SearchDictionarySelector.call)
    end

    def quote(value)
      connection.quote(value)
    end
end
