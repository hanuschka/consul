# What the forms in the dialog of a list have in common.
module Adm::ListDialogHelper
  # One option of adm/list_dialog/choices. Color and icon are those of the record, if it has them.
  def list_dialog_choice(label, value, record: nil, hint: nil, data: {})
    { label: label, value: value.to_s, hint: hint, data: data,
      color: record&.color, icon: record&.icon }
  end

  def list_dialog_mark_style(color)
    return unless color.to_s.match?(/\A#\h{6}\z/)

    "background-color: #{color}; color: #{pick_text_color(color)}"
  end
end
