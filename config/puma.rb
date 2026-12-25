# frozen_string_literal: true

# MCP sessions and the Telegram polling thread live in this process.
workers 0

bot = nil
after_booted do
  token = ENV["TELEGRAM_BOT_TOKEN"].to_s.strip
  if token.empty?
    Rails.logger.warn(I18n.t("telegram.errors.missing_token"))
  elsif !Rails.env.test?
    bot ||= TelegramBotService.new(Telegram::Bot::Client.new(token, timeout: 3))
    bot.start
  end
end

after_stopped { bot&.stop }
