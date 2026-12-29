# The picture of the project's board behind the drawn box of a Mitmachbox
# phase (Mitmachbox::PublicTafelImage). A request of its own, so the projekt
# page never waits for the platform.
class MitmachboxScenesController < ApplicationController
  skip_authorization_check only: :tafel_image

  # The browser asks again after this long; a board that did not change is
  # then answered with 304 from the cached lookup.
  BROWSER_TTL = 1.minute

  # Without a picture the page shows its plain board. A projekt the visitor may
  # not see is a 404; no board yet or the platform away is an empty answer, as
  # that is an everyday case and no error in the visitor's browser.
  def tafel_image
    projekt_phase = ProjektPhase::MitmachboxPhase.find_by(id: params[:id])
    return head :not_found unless projekt_phase && visible?(projekt_phase)

    tafel = Mitmachbox::PublicTafelService.call(projekt_phase)
    return head :no_content if tafel.blank?

    expires_in BROWSER_TTL
    return unless stale?(etag: Mitmachbox::PublicTafelImage.cache_key(tafel), template: false)

    jpeg = Mitmachbox::PublicTafelImage.call(tafel)
    return head :no_content if jpeg.blank?

    send_data jpeg, type: "image/jpeg", disposition: "inline"
  end

  private

    def visible?(projekt_phase)
      projekt_phase.projekt.visible_for?(current_user) || projekt_phase.managed_by?(current_user)
    end
end
