# frozen_string_literal: true

# The window on "Mein Konto" that the mark "Es fehlen: ... Ergänzen" opens (decided by
# Tobias on 04.12., see galerie/nutzerkonto/ENTSCHEIDUNGEN.md): the same window as under a
# poll, with a field for each thing the account lacks. Only what is empty is filled; what is
# there changes through the form "Daten aktualisieren" and the verification.
#
# Where the instance keeps a register of addresses, the address is chosen from it in that
# form: the window then asks for the rest and points there (address_path).
class Users::MissingDataWindowComponent < ApplicationComponent
  DIALOG_ID = "account-data-gate"
  KEYS = "custom.account.missing_data.window"

  def initialize(fields:, address_path: nil)
    @fields = fields
    @address_path = address_path
  end

  def render?
    @fields.any?
  end
end
