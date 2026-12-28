# The logo of a provider of offers (Offer::Provider), shown wherever the provider is named.
# It always stands next to the name, so it carries no text alternative of its own. Both
# helpers answer nil without a logo: the caller then keeps its placeholder (icon, initials).
module OfferProvidersHelper
  def offer_provider_logo_url(provider)
    logo = provider&.logo

    url_for(logo.variant(:logo)) if logo
  end

  def offer_provider_logo_tag(provider, **options)
    url = offer_provider_logo_url(provider)

    image_tag(url, alt: "", loading: "lazy", **options) if url
  end
end
