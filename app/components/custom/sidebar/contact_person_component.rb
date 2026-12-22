# frozen_string_literal: true

# Who answers questions about an entry (a Vorhaben, an offer): a card of the side column of
# the detail page with the person in a line on top and one row each to write, call or open
# the website (ResourcePage::CardComponent).
class Sidebar::ContactPersonComponent < ApplicationComponent
  attr_reader :name, :role, :phone, :email, :website, :icon, :image_url

  # icon: a Font Awesome name shown instead of the initials, e.g. "building"
  # for an organisation.
  # image_url: a picture shown in full instead of icon and initials, e.g. the logo of the
  # organisation.
  def initialize(name: nil, role: nil, phone: nil, email: nil, website: nil, icon: nil, image_url: nil)
    @name = name
    @role = role
    @phone = phone
    @email = email
    @website = website
    @icon = icon
    @image_url = image_url
  end

  def render?
    [name, role, phone, email, website].any?(&:present?)
  end

  def who?
    name.present? || role.present?
  end

  def initials
    words = name.to_s.split
    names = words.reject { |word| word.end_with?(".") }.presence || words
    [names.first, (names.last if names.size > 1)].compact.map { |part| part[0] }.join.upcase
  end

  def phone_linkable?
    phone.match?(/\d/)
  end

  def phone_href
    "tel:#{phone.gsub(/[^0-9+]/, "")}"
  end

  # The address without scheme, "www." and path: short enough for one row.
  def website_label
    URI.parse(website).host.to_s.delete_prefix("www.").presence || website
  rescue URI::InvalidURIError
    website
  end

  def email_suffix
    " #{t(".to_name", name: name)}" if name.present?
  end
end
