class Sms::Result
  attr_reader :message_id, :error, :limit_reached

  def self.success(message_id: nil)
    new(success: true, message_id: message_id)
  end

  def self.failure(error)
    new(success: false, error: error)
  end

  def self.limit_reached(limit)
    new(success: false, error: "#{limit} SMS limit reached", limit_reached: limit)
  end

  def initialize(success:, message_id: nil, error: nil, limit_reached: nil)
    @success = success
    @message_id = message_id
    @error = error
    @limit_reached = limit_reached
  end

  def success?
    @success
  end

  def limit_reached?
    limit_reached.present?
  end
end
