class CoverVideos::ProcessJob < ApplicationJob
  queue_as :default

  self.max_run_time = 20.minutes
  self.max_attempts = 3

  discard_on ActiveJob::DeserializationError

  def perform(cover_video)
    CoverVideos::ProcessService.new(cover_video).call
  end
end
