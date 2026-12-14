# frozen_string_literal: true

# A window above the page for what stands between a citizen and taking part: the frame
# (close button, mark, title, text) around what the caller puts into it. Any element with
# the class js-poll-gate-open opens it; js-poll-gate-close, a click beside it and Escape
# close it (poll_gate.js). On a phone it is a sheet from below
# (components/shared/gate_window.scss).
#
# Used under a poll (Polls::GateComponent) and on "Mein Konto" for the missing data of the
# account (Users::MissingDataWindowComponent). The classes keep the name of the first use.
#
# A window that only shows something, such as the warning of a category in the report form,
# passes behaviour: "dt-window": it is then opened by its caller and closed by dt_window.js,
# so it stays apart from the window of a poll on the same page.
class Shared::GateWindowComponent < ApplicationComponent
  def initialize(id:, kind:, icon:, title:, text: nil, behaviour: "poll-gate")
    @id = id
    @kind = kind
    @icon = icon
    @title = title
    @text = text
    @behaviour = behaviour
  end

  def title_id
    "#{@id}-title"
  end
end
