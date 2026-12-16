module Adm::UsersHelper
  def adm_user_status_badge(user)
    if user.hidden?
      ["hidden", :danger]
    elsif user.confirmed?
      ["confirmed", :success]
    else
      ["unconfirmed", :warning]
    end
  end
end
