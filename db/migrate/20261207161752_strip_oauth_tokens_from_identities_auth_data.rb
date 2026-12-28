class StripOauthTokensFromIdentitiesAuthData < ActiveRecord::Migration[7.2]
  class Identity < ActiveRecord::Base
    self.table_name = "identities"
  end

  def up
    stripped = 0

    Identity.where.not(provider: "bund_id").where("auth_data LIKE ?", "%token%").find_each do |identity|
      auth_data = parsed_auth_data(identity.auth_data)
      next if auth_data.nil?

      auth_data_without_tokens = without_tokens(auth_data)
      next if auth_data_without_tokens == auth_data

      identity.update_columns(auth_data: auth_data_without_tokens.to_json)
      stripped += 1
    end

    say "identities: removed the OAuth tokens of #{stripped} identities"
  end

  def down
  end

  private

    def parsed_auth_data(raw_auth_data)
      auth_data = JSON.parse(raw_auth_data)
      auth_data.is_a?(Hash) ? auth_data : nil
    rescue JSON::ParserError
      nil
    end

    def without_tokens(auth_data)
      auth_hash = auth_data.except("credentials")
      extra = auth_hash["extra"]

      if extra.is_a?(Hash)
        auth_hash["extra"] = extra.except("access_token", "id_token")
      end

      auth_hash
    end
end
