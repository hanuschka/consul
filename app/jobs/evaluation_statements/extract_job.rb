class EvaluationStatements::ExtractJob < ApplicationJob
  queue_as :default
  self.max_run_time = Ai::Settings::JOB_MAX_RUN_TIME

  def perform(projekt_phase_id, run, failures = 0, any_success = false, restart: false, themes_built: false)
    projekt_phase = ProjektPhase.find_by(id: projekt_phase_id)

    return unless projekt_phase

    EvaluationStatements::Run.call(projekt_phase, run, failures: failures, any_success: any_success,
                                                       restart: restart, themes_built: themes_built)
  end
end
