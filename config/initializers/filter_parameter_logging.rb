# Be sure to restart your server when you modify this file.

# Configure sensitive parameters which will be filtered from the log file.
Rails.application.config.filter_parameters += [
  :password, :authorization, :url_secret, :preview_token, :SAMLResponse, :RelayState,
  # Mitmachbox phase on the project page: the citizens' free texts and their access code.
  :mitmachbox_open_answers, :access_code
]
