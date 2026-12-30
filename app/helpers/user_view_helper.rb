# The "Nutzeransicht" of the admin bar shows a page as the person would see it without staff
# rights. What only those rights show carries js-studio-hide-on-preview.
module UserViewHelper
  # The person may do this as a citizen, not only as administrator or manager.
  def citizen_can?(action, subject)
    return can?(action, subject) if current_user.blank?

    @citizen_ability ||= Abilities::Common.new(current_user)
    @citizen_ability.can?(action, subject)
  end

  # Whom lists, navigation, maps and counts are built for. In the user view that is a
  # citizen without user groups: no drafts, no projekts of groups, the same for
  # administrators and projekt managers.
  def listing_user
    studio_user_view_active? ? nil : current_user
  end

  # What the listing user may read, for lists filtered by abilities.
  def listing_ability
    studio_user_view_active? ? Ability.new(nil) : current_ability
  end
end
