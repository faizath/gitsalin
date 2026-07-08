# Email notifications for sync results (PRD/01 FR-034). Delivery is gated on SMTP
# configuration; without SMTP, mails are simply not sent.
class SyncMailer < ApplicationMailer
  def result(to, payload)
    @payload = payload
    @repo = payload.dig("repository", "name")
    @status = payload["event"].to_s.sub("sync.", "")
    mail(to: to, subject: "[gitsalin] #{@repo} sync #{@status}")
  end
end
