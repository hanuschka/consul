class FormularFollowUpLetters::RefreshDraftRecipientEmailsService < ApplicationService
  UPDATE_SQL = <<~SQL.squish.freeze
    UPDATE formular_follow_up_letter_recipients AS recipients
    SET email = NULLIF(BTRIM(answers.answers ->> CAST(:key AS text)), ''), updated_at = NOW()
    FROM formular_answers AS answers, formular_follow_up_letters AS letters
    WHERE answers.id = recipients.formular_answer_id
      AND letters.id = recipients.formular_follow_up_letter_id
      AND letters.formular_id = :formular_id
      AND letters.sent_at IS NULL
      AND recipients.email IS DISTINCT FROM NULLIF(BTRIM(answers.answers ->> CAST(:key AS text)), '')
  SQL

  def initialize(formular)
    @formular = formular
  end

  def call
    sql = FormularFollowUpLetterRecipient.sanitize_sql_array(
      [UPDATE_SQL, { key: @formular.confirmation_email_field&.key, formular_id: @formular.id }]
    )

    FormularFollowUpLetterRecipient.connection.exec_update(sql)
  end
end
