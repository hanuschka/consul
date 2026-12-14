class ServiceResult
  # note: an optional symbol a successful result carries when it succeeded
  # only in part (e.g. Mitmachbox::SyncRemoteSurveyService's :foreign_project).
  attr_reader :data, :error, :fallback_text, :error_details, :note

  def initialize(success:, data: {}, error: nil, fallback_text: nil, error_details: {}, note: nil)
    @success = success
    @data = data
    @error = error
    @fallback_text = fallback_text
    @error_details = error_details
    @note = note
  end

  def success?
    @success
  end

  def self.success(data = {})
    new(success: true, data: data)
  end

  def self.failure(error:, fallback_text: nil, error_details: {})
    new(success: false, error: error, fallback_text: fallback_text, error_details: error_details)
  end

  def method_missing(method, *args)
    @data[method]
  end

  def respond_to_missing?(method, include_private = false)
    @data.key?(method) || super
  end
end
