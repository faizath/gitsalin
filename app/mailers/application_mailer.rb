class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", "gitsalin@localhost")
  layout "mailer"
end
