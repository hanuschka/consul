FormularFollowUpLetterDeliverability = Struct.new(
  :confirmation_field_present, :selected_count, :deliverable_count,
  keyword_init: true
) do
  def reason
    if !confirmation_field_present
      :no_confirmation_field
    elsif selected_count.zero?
      :no_recipients
    elsif deliverable_count.zero?
      :no_addresses
    end
  end

  def sendable?
    reason.nil?
  end
end
