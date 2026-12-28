require "csv"

module Offers
  class CsvImport < ApplicationService
    FIXED_COLUMNS = %i[
      provider title short_description times costs registration address
      contact_name contact_phone contact_email contact_website expires_on latitude longitude
    ].freeze
    REQUIRED_COLUMNS = %i[provider title short_description].freeze
    GROUP_COLUMNS = {
      "offer_type" => :offer_type, "target_group" => :target_group, "costs" => :costs_category,
      "accessibility" => :accessibility, "social_area" => :social_area
    }.freeze
    TEXT_ATTRIBUTES = %i[address contact_name contact_phone contact_email contact_website].freeze
    TRANSLATED_ATTRIBUTES = %i[title times costs registration].freeze
    VALUE_SEPARATOR = ",".freeze
    FORMULA_START = /\A[=+\-@]/
    MAX_ROWS = 500
    MAP_ZOOM = 15

    Row = Struct.new(:line, :title, :offer, :status, :errors, keyword_init: true) do
      def failed?
        status == :failed
      end
    end
    Result = Struct.new(:rows, :file_errors, keyword_init: true) do
      %i[created updated unchanged failed].each do |status|
        define_method(:"#{status}_count") { rows.count { |row| row.status == status } }
      end
    end

    def self.headers(groups = Offer::CategoryGroup.filled)
      FIXED_COLUMNS.map { |column| column_header(column) } + groups.map { |group| group_header(group) }
    end

    def self.column_header(column, locale: I18n.default_locale)
      I18n.t("adm.offers.imports.columns.#{column}", locale: locale)
    end

    def self.group_header(group)
      Globalize.with_locale(I18n.default_locale) { group.name.to_s }
    end

    def self.group_column(group)
      GROUP_COLUMNS[group.key]
    end

    def self.id_header
      I18n.t("adm.offers.imports.columns.id", locale: I18n.default_locale)
    end

    def self.sample
      rows = I18n.t("adm.offers.imports.sample_rows", locale: I18n.default_locale)
      groups = Offer::CategoryGroup.filled.to_a

      "\uFEFF" + CSV.generate(col_sep: ";") do |csv|
        csv << headers(groups)
        rows.each do |row|
          csv << (FIXED_COLUMNS.map { |column| row[column] } +
                  groups.map { |group| row[group_column(group)] })
        end
      end
    end

    def initialize(content, author:)
      @content = utf8(content.to_s).delete_prefix("\uFEFF")
      @author = author
    end

    def call
      table = parse
      return Result.new(rows: [], file_errors: [t("errors.unreadable")]) if table.nil?

      missing = missing_columns(table.headers)
      return Result.new(rows: [], file_errors: [t("errors.missing_columns", columns: missing.join(", "))]) if missing.any?
      return Result.new(rows: [], file_errors: [t("errors.too_many_rows", max: MAX_ROWS)]) if table.size > MAX_ROWS

      rows = table.each.with_index(2).reject { |row, _| row.fields.all?(&:blank?) }.map do |row, line|
        import_row(normalized(row), line)
      end

      Result.new(rows: rows, file_errors: [])
    end

    private

      attr_reader :content, :author

      def parse
        return if content.blank?

        CSV.parse(content, headers: true, col_sep: column_separator, skip_blanks: true)
      rescue CSV::MalformedCSVError
        nil
      end

      def column_separator
        header_line = content.lines.first.to_s
        header_line.count(";") >= header_line.count(",") ? ";" : ","
      end

      def groups
        @groups ||= Offer::CategoryGroup.filled.to_a
      end

      def header_keys
        @header_keys ||= former_header_keys
                         .merge(former_group_header_keys)
                         .merge(group_header_keys)
                         .merge(current_header_keys)
                         .merge(normalize_header(self.class.id_header) => :id)
      end

      def current_header_keys
        FIXED_COLUMNS.to_h { |column| [normalize_header(self.class.column_header(column)), column] }
      end

      def group_header_keys
        groups.to_h { |group| [normalize_header(self.class.group_header(group)), group] }
      end

      # The names a column had before, in any language: a file exported before a column was
      # renamed still imports all its values instead of emptying that column.
      def former_header_keys
        former_headers.each_with_object({}) do |(column, header), keys|
          keys[normalize_header(header)] = column if FIXED_COLUMNS.include?(column)
        end
      end

      def former_group_header_keys
        groups.each_with_object({}) do |group, keys|
          column = self.class.group_column(group)
          next if column.nil?

          keys[normalize_header(self.class.column_header(column))] = group
          former_headers.each { |former, header| keys[normalize_header(header)] = group if former == column }
        end
      end

      def former_headers
        @former_headers ||= I18n.available_locales.flat_map do |locale|
          I18n.t("adm.offers.imports.former_columns", locale: locale, default: {}).map do |key, header|
            [key.to_sym, header]
          end
        end
      end

      def normalize_header(header)
        header.to_s.strip.downcase
      end

      def missing_columns(headers)
        present = headers.compact.map { |header| header_keys[normalize_header(header)] }
        missing_groups = groups.select(&:required?) - present

        (REQUIRED_COLUMNS - present).map { |column| I18n.t("adm.offers.imports.columns.#{column}") } +
          missing_groups.map { |group| self.class.group_header(group) }
      end

      def normalized(row)
        row.each_with_object({}) do |(header, value), values|
          key = header_keys[normalize_header(header)]
          values[key] = without_formula_guard(value.to_s.strip) if key
        end
      end

      def without_formula_guard(value)
        unguarded = value.delete_prefix("'")
        unguarded.match?(FORMULA_START) ? unguarded : value
      end

      def import_row(values, line)
        errors = []
        existing = find_existing(values[:id], errors)
        provider = find_provider(values[:provider], errors)
        categories = find_categories(values, errors)
        expires_on = parse_date(values[:expires_on], errors)
        map_location = parse_location(values, errors)

        return failed_row(line, values, errors) if errors.any?

        if existing
          categories = categories_with_untouched_groups(existing, values, categories)
          update_offer(existing, values, provider, categories, expires_on, map_location, line)
        else
          create_offer(values, provider, categories, expires_on, map_location, line)
        end
      end

      def create_offer(values, provider, categories, expires_on, map_location, line)
        offer = build_offer(values, provider, categories, expires_on, map_location)
        return failed_row(line, values, offer.errors.full_messages) unless offer.save

        Row.new(line: line, title: values[:title], offer: offer, status: :created, errors: [])
      end

      def update_offer(offer, values, provider, categories, expires_on, map_location, line)
        assign_changes(offer, values, provider, expires_on)
        categories_changed = offer.category_ids.sort != categories.map(&:id).sort
        location_changed = pin_of(offer) != map_location&.values_at(:latitude, :longitude)

        unless offer.changed? || categories_changed || location_changed
          return Row.new(line: line, title: values[:title], offer: offer, status: :unchanged, errors: [])
        end

        saved = Offer.transaction do
          offer.category_ids = categories.map(&:id) if categories_changed
          replace_location(offer, map_location) if location_changed
          (offer.save && (offer.saved_changes? || offer.touch)) || raise(ActiveRecord::Rollback)
        end

        return failed_row(line, values, offer.errors.full_messages) unless saved

        Row.new(line: line, title: values[:title], offer: offer, status: :updated, errors: [])
      end

      def assign_changes(offer, values, provider, expires_on)
        Globalize.with_locale(I18n.default_locale) do
          (TEXT_ATTRIBUTES + TRANSLATED_ATTRIBUTES).each do |attribute|
            next if comparable(offer.public_send(attribute)) == comparable(values[attribute])

            offer.public_send(:"#{attribute}=", values[attribute].presence)
          end

          if Offers::CsvExport.plain_text(offer.short_description).to_s != comparable(values[:short_description])
            offer.short_description = html_paragraphs(values[:short_description])
          end
        end

        offer.provider = provider unless offer.provider == provider
        offer.expires_on = expires_on unless offer.expires_on == expires_on
      end

      def comparable(text)
        text.to_s.gsub(/\r\n?/, "\n").strip
      end

      def pin_of(offer)
        offer.map_location&.pin_coordinates&.values_at(:latitude, :longitude)
      end

      def replace_location(offer, map_location)
        if map_location.nil?
          offer.map_location.destroy!
          offer.association(:map_location).reset
        elsif offer.map_location
          offer.map_location.update!(map_location)
        else
          offer.create_map_location!(map_location)
        end
      end

      def failed_row(line, values, errors)
        Row.new(line: line, title: values[:title], status: :failed, errors: errors)
      end

      def find_existing(id, errors)
        return if id.blank?

        offer = Offer.find_by(id: id) if id.match?(/\A\d+\z/)
        errors << t("errors.unknown_offer", id: id) if offer.nil?
        offer
      end

      def build_offer(values, provider, categories, expires_on, map_location)
        Globalize.with_locale(I18n.default_locale) do
          offer = Offer.new(values.slice(*TEXT_ATTRIBUTES, *TRANSLATED_ATTRIBUTES).compact_blank)
          offer.short_description = html_paragraphs(values[:short_description])
          offer.assign_attributes(author: author, provider: provider, expires_on: expires_on)
          categories.each { |category| offer.category_assignments.build(category: category) }
          offer.build_map_location(map_location) if map_location
          offer
        end
      end

      def find_provider(name, errors)
        if name.blank?
          errors << t("errors.missing_provider")
          return
        end

        matches = providers_by_name.fetch(name.downcase, [])
        errors << t("errors.unknown_provider", name: name) if matches.empty?
        errors << t("errors.ambiguous_provider", name: name) if matches.many?
        matches.first if matches.one?
      end

      def providers_by_name
        @providers_by_name ||= Offer::Provider.all.group_by { |provider| provider.name.to_s.strip.downcase }
      end

      def find_categories(values, errors)
        groups.select { |group| values.key?(group) }.flat_map do |group|
          values[group].to_s.split(VALUE_SEPARATOR).map(&:strip).compact_blank.filter_map do |name|
            category = categories_by_group_and_name[[group.id, name.downcase]]
            if category.nil?
              errors << t("errors.unknown_category", name: name, kind: self.class.group_header(group))
            end
            category
          end
        end.uniq
      end

      def categories_with_untouched_groups(offer, values, categories)
        imported_group_ids = groups.select { |group| values.key?(group) }.map(&:id)
        untouched = offer.categories.reject do |category|
          category.offer_category_group_id.in?(imported_group_ids)
        end

        (untouched + categories).uniq
      end

      def categories_by_group_and_name
        @categories_by_group_and_name ||= Globalize.with_locale(I18n.default_locale) do
          Offer::Category.includes(:translations).to_h do |category|
            [[category.offer_category_group_id, category.name.to_s.strip.downcase], category]
          end
        end
      end

      def parse_date(value, errors)
        return if value.blank?

        Date.strptime(value, value.include?(".") ? "%d.%m.%Y" : "%Y-%m-%d")
      rescue Date::Error
        errors << t("errors.invalid_date", value: value)
        nil
      end

      def parse_location(values, errors)
        latitude, longitude = values.values_at(:latitude, :longitude)
        return if latitude.blank? && longitude.blank?

        coordinates = [latitude, longitude].map { |value| Float(value.to_s.tr(",", "."), exception: false) }
        if coordinates.any?(&:nil?)
          errors << t("errors.invalid_location")
          return
        end

        latitude, longitude = coordinates
        {
          latitude: latitude, longitude: longitude, zoom: MAP_ZOOM, skip_masterportal_geocoding: true,
          features: {
            type: "FeatureCollection",
            features: [{ type: "Feature", geometry: { type: "Point", coordinates: [longitude, latitude] },
                         properties: {} }]
          }
        }
      end

      def html_paragraphs(text)
        return if text.blank?

        text.split(/\R{2,}/).map { |paragraph| "<p>#{ERB::Util.html_escape(paragraph.strip).gsub(/\R/, "<br>")}</p>" }.join
      end

      def utf8(text)
        text = text.dup.force_encoding("UTF-8")
        text.valid_encoding? ? text : text.force_encoding("Windows-1252").encode("UTF-8")
      end

      def t(key, **options)
        I18n.t("adm.offers.imports.#{key}", **options)
      end
  end
end
