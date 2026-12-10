# In place of the page of an iframe phase that somebody may not see (Tobias, 06.12.2026,
# galerie/iframe): the card of a formular that somebody may not fill in, with the sentence
# about a content instead of a formular. The template is the one of FormularAnswers::GateComponent.
#
#   render Projekts::IframeGateComponent.new(projekt_phase, :not_logged_in)
class Projekts::IframeGateComponent < FormularAnswers::GateComponent
  private

    def title
      return t("custom.projekt_phases.iframe_gate.other_title") if group == :other

      super
    end

    def sentence
      return t("custom.projekt_phases.iframe_gate.login_text") if login?

      super
    end
end
