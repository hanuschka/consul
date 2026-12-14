# The "Nutzeransicht" of the admin bar shows a page as the person would see it without staff
# rights. What only those rights show carries js-studio-hide-on-preview.
module UserViewHelper
  # The person may do this as a citizen, not only as administrator or manager.
  def citizen_can?(action, subject)
    return can?(action, subject) if current_user.blank?

    @citizen_ability ||= Abilities::Common.new(current_user)
    @citizen_ability.can?(action, subject)
  end
end
