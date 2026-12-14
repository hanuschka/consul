class Users::ImportOauthAvatarService < ApplicationService
  def initialize(user, auth)
    @user = user
    @auth = auth
  end

  def call
    return if @auth.info.image.blank?
    return if @user.image.present?

    image_data = Image.download_from_url(download_url)
    return if image_data.nil?

    image = Image.new(title: "avatar", imageable: @user, user: @user)
    image.attachment.attach(io: StringIO.new(image_data), filename: "avatar.jpg", content_type: "image/jpg")
    image.save
  rescue StandardError => error
    # A missing avatar must never cost the login, and the download URL can
    # carry an access token, so only the error class is logged.
    Rails.logger.warn("OAuth avatar import failed: #{error.class}")
    nil
  end

  private

    # Facebook leaves the access token out of its picture URL, yet serves the
    # picture only with one. The token goes into the download, never a record.
    def download_url
      if @auth.provider != "facebook" || @auth.credentials&.token.blank?
        return @auth.info.image
      end

      image_uri = URI.parse(@auth.info.image)
      query = URI.decode_www_form(image_uri.query.to_s) << ["access_token", @auth.credentials.token]
      image_uri.query = URI.encode_www_form(query)
      image_uri.to_s
    end
end
