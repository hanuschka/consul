require "csv"

module CsvColumn
  Result = Struct.new(:values, :error, keyword_init: true)

  def self.read(file_path, headers:)
    content = utf8(File.binread(file_path)).delete_prefix("\uFEFF")
    table = CSV.parse(
      content,
      headers: true,
      col_sep: column_separator(content),
      header_converters: ->(name) { normalize_header(name) },
      skip_blanks: true
    )
    column = headers.map { normalize_header(it) }.find { table.headers.include?(it) }

    if column.nil?
      return Result.new(values: [], error: :missing_column)
    end

    Result.new(values: table[column].reject(&:blank?), error: nil)
  rescue CSV::MalformedCSVError, EncodingError, SystemCallError
    Result.new(values: [], error: :unreadable)
  end

  def self.normalize_header(header)
    header.to_s.strip.downcase
  end

  def self.column_separator(content)
    header_line = content.lines.first.to_s
    header_line.count(";") > header_line.count(",") ? ";" : ","
  end

  def self.utf8(content)
    text = content.dup.force_encoding("UTF-8")
    text.valid_encoding? ? text : text.force_encoding("Windows-1252").encode("UTF-8")
  end

  private_class_method :normalize_header, :column_separator, :utf8
end
