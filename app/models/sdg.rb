module SDG
  # The goals shown on an instance are either the 17 UN goals or the list the
  # municipality maintains itself in /adm, never both.
  OWN_GOALS_SETTING = "sdg_own_goals.active".freeze
  OWN_GOALS_HEADING_SETTING = "sdg_own_goals.heading".freeze

  def self.table_name_prefix
    "sdg_"
  end

  def self.own_goals?
    Setting[OWN_GOALS_SETTING].present?
  end

  # The heading of the goals on the public site. The UN goals keep the text of
  # the place they are shown in.
  def self.goals_heading(un_heading)
    return un_heading if !own_goals?

    MachineTranslation::SettingText.call(OWN_GOALS_HEADING_SETTING).presence ||
      I18n.t("custom.sdg.goals.own_heading")
  end
end
