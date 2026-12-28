class StripAccessTokensFromUsersAuthImageLink < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL.squish
      UPDATE users
      SET auth_image_link = regexp_replace(
        regexp_replace(auth_image_link, 'access_token=[^&]*&?', '', 'g'),
        '[?&]$',
        ''
      )
      WHERE auth_image_link LIKE '%access_token=%'
    SQL
  end

  def down
  end
end
