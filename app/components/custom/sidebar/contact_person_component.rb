# frozen_string_literal: true

class Sidebar::ContactPersonComponent < ApplicationComponent
  attr_reader :name, :role, :phone, :email, :website, :icon

  # icon: a Font Awesome name shown instead of the initials, e.g. "building"
  # for an organisation.
  def initialize(name: nil, role: nil, phone: nil, email: nil, website: nil, icon: nil)
    @name = name
    @role = role
    @phone = phone
    @email = email
    @website = website
    @icon = icon
  end

  def render?
    [name, role, phone, email, website].any?(&:present?)
  end

  def heading_id
    @heading_id ||= "sidebar-contact-person-#{SecureRandom.hex(4)}"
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

  # The first way to get in touch is the main action of the card.
  def primary_action
    return :email if email.present?
    return :phone if phone.present? && phone_linkable?

    :website if website.present?
  end

  def action_class(kind)
    class_names("button", "expanded", "sidebar-contact-person--action", hollow: kind != primary_action)
  end
end
