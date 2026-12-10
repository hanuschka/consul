# What Consul vouches for when it passes a web answer on to the platform:
# "consul_verified" for a level-three verified user, "consul_account" for a
# signed-in user with a confirmed e-mail where the phase counts registered
# accounts (feature.mitmachbox.confirmation_level), nil otherwise. Guests and
# anonymous visitors are never vouched for; their answers arrive unconfirmed.
class Mitmachbox::ConfirmationFor
  def self.call(user:, phase:)
    return if user.blank? || user.guest?
    return "consul_verified" if user.level_three_verified?

    "consul_account" if phase.confirmation_level == "registered" && user.confirmed?
  end
end
