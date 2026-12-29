# Build OAuth callback URLs from the configured host, never the Host header.
url_options = Rails.application.config.action_mailer.default_url_options.to_h

if url_options[:host].present?
  OmniAuth.config.full_host = ActionDispatch::Http::URL.full_url_for(
    url_options.slice(:host, :protocol, :port)
  )
end
