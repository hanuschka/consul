require "csv"

class Geocoding::AddressImport < ApplicationService
  BATCH_SIZE = 1000
  COMPARED_ATTRIBUTES = %w[street house_number postcode place latitude longitude].freeze

  Result = Struct.new(:added, :changed, :removed, :skipped_lines, keyword_init: true) do
    def to_s
      "#{added} added, #{changed} changed, #{removed} removed, #{skipped_lines.size} skipped" \
        "#{" (lines #{skipped_lines.join(", ")})" if skipped_lines.any?}"
    end
  end

  def initialize(path)
    @path = path
  end

  def call
    rows, skipped_lines = read_rows
    existing = existing_values
    oids = rows.map { |row| row["oid"] }
    removed_oids = existing.keys - oids

    result = Result.new(
      added: oids.count { |oid| !existing.key?(oid) },
      changed: rows.count { |row| existing.key?(row["oid"]) && existing[row["oid"]] != comparable(row) },
      removed: removed_oids.size,
      skipped_lines: skipped_lines
    )

    Geocoding::Address.transaction do
      rows.each_slice(BATCH_SIZE) { |batch| Geocoding::Address.upsert_all(batch, unique_by: :oid) }
      removed_oids.each_slice(BATCH_SIZE) { |batch| Geocoding::Address.where(oid: batch).delete_all }
    end

    result
  end

  private

    attr_reader :path

    def read_rows
      rows = {}
      skipped_lines = []

      CSV.foreach(path, headers: true, encoding: "bom|utf-8").with_index(2) do |line, line_number|
        row = build_row(line)

        if row
          rows[row["oid"]] = row
        else
          skipped_lines << line_number
        end
      end

      [rows.values, skipped_lines]
    end

    def build_row(line)
      oid, street, house_number = line.values_at("oid", "strasse", "hausnummer_voll").map do |value|
        value.to_s.strip
      end
      return if [oid, street, house_number].any?(&:blank?)

      latitude = coordinate(line["lat"], 90)
      longitude = coordinate(line["lng"], 180)
      return if latitude.nil? || longitude.nil?

      postcode = line["plz"].to_s.strip.presence
      place = line["ort"].to_s.strip.presence

      {
        "oid" => oid,
        "street" => street,
        "house_number" => house_number,
        "postcode" => postcode,
        "place" => place,
        "latitude" => latitude,
        "longitude" => longitude,
        "search_text" => Geocoding::Address.search_text_for(street:, house_number:, postcode:, place:)
      }
    end

    def coordinate(value, limit)
      number = BigDecimal(value.to_s.strip).round(7)
      number if number.abs <= limit
    rescue ArgumentError
      nil
    end

    def existing_values
      Geocoding::Address.pluck(:oid, *COMPARED_ATTRIBUTES).to_h { |oid, *values| [oid, values] }
    end

    def comparable(row)
      row.values_at(*COMPARED_ATTRIBUTES)
    end
end
