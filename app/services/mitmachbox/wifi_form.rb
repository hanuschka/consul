# Form object of one Wi-Fi network of a box's loan: the network name (SSID),
# a write-only password and the open-network checkbox. The SSID is set on
# create only: Consul offers no rename (the platform would take one), so an
# update carries just the password or the open flag. Lengths (SSID up to 32 bytes, password 8 to 63
# characters) are the platform's to judge, its sentence comes back verbatim.
class Mitmachbox::WifiForm
  include ActiveModel::Model

  MAX_NETWORKS = 5
  I18N_SCOPE = "adm.projekts.mitmachbox.boxes.wifi_form.errors".freeze

  attr_reader :ssid, :open
  attr_accessor :password

  validate :ssid_present, on: :create
  validate :password_present_unless_open

  def initialize(attributes = {})
    attributes = attributes.to_h.symbolize_keys
    self.ssid = attributes[:ssid]
    self.password = attributes[:password]
    self.open = attributes[:open]
  end

  def ssid=(value)
    @ssid = value.to_s.strip
  end

  # A checkbox sends "1" (checked) or "0" (the hidden field).
  def open=(value)
    @open = ActiveModel::Type::Boolean.new.cast(value) || false
  end

  alias_method :open?, :open

  # nil makes (or keeps) the network open, otherwise the password as typed.
  def password_for_api
    open? ? nil : password
  end

  private

    def ssid_present
      errors.add(:ssid, I18n.t("#{I18N_SCOPE}.ssid")) if ssid.empty?
    end

    # Not stripped: spaces are valid in a Wi-Fi password.
    def password_present_unless_open
      return if open? || password.to_s.length.positive?

      errors.add(:password, I18n.t("#{I18N_SCOPE}.password"))
    end
end
