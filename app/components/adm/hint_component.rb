class Adm::HintComponent < ApplicationComponent
  attr_reader :panel_id

  # open: shown right away, for a page nobody understands without it.
  def initialize(open: false)
    @open = open
    @panel_id = "adm-hint-panel-#{SecureRandom.hex(4)}"
  end

  def open?
    @open
  end
end
