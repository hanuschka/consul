class IndividualGroupValues::CsvEmails < ApplicationService
  HEADERS = ["Email", "E-Mail"].freeze

  Result = Struct.new(:emails, :invalid_count, :error, keyword_init: true)

  def initialize(file_path)
    @file_path = file_path
  end

  def call
    column = CsvColumn.read(@file_path, headers: HEADERS)

    if column.error
      return Result.new(emails: [], invalid_count: 0, error: column.error)
    end

    addresses = column.values.map { IndividualGroupValue.valid_email_address(it) }
    emails = addresses.compact.uniq

    Result.new(
      emails: emails,
      invalid_count: addresses.count(&:nil?),
      error: emails.empty? ? :no_valid_address : nil
    )
  end
end
