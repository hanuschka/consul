# frozen_string_literal: true

# A window above the page for what stands between a citizen and taking part: the frame
# (close button, mark, title, text) around what the caller puts into it. Any element with
# the class js-poll-gate-open opens it; js-poll-gate-close, a click beside it and Escape
# close it (poll_gate.js). On a phone it is a sheet from below
# (components/shared/gate_window.scss).
#
# Used under a poll (Polls::GateComponent) and on "Mein Konto" for the missing data of the
# account (Users::MissingDataWindowComponent). The classes keep the name of the first use.
class Shared::GateWindowComponent < ApplicationComponent
  def initialize(id:, kind:, icon:, title:, text: nil)
    @id = id
    @kind = kind
    @icon = icon
    @title = title
    @text = text
  end

  def title_id
    "#{@id}-title"
  end
end
