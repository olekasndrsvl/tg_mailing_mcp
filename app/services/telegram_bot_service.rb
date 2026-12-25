# frozen_string_literal: true

class TelegramBotService
  def initialize(client)
    @client = client
  end

  def start
    return if @thread&.alive?

    @shutdown = Queue.new
    @thread = Thread.new do
      Thread.current.name = "telegram-polling"
      Rails.logger.info(I18n.t("telegram.polling_started"))
      listen
    ensure
      Rails.logger.info(I18n.t("telegram.polling_stopped"))
    end
  end

  def stop
    return unless @thread

    @shutdown.close
    @client.stop
    @thread.join(5)
  end

  private

  def listen
    until @shutdown.closed?
      begin
        @client.listen { |message| handle(message) }
      rescue Telegram::Bot::Exceptions::ResponseError, Faraday::Error => error
        Rails.logger.warn(I18n.t("telegram.errors.polling", error: error.class.name))
        @shutdown.pop(timeout: 5)
      end
    end
  end

  def handle(message)
    return unless message.is_a?(Telegram::Bot::Types::Message)

    case message.text
    when "/start"
      return unless message.chat.type == "private"

      user = Rails.application.executor.wrap { User.register_from_telegram!(message) }
      language = message.from.language_code.to_s.split("-").first
      locale = %w[ru en].include?(language) ? language : I18n.default_locale
      text = I18n.t("telegram.registered", id: user.id, locale: locale)
      @client.api.send_message(chat_id: user.chat_id, text: text)
    when "/ping"
      @client.api.send_message(chat_id: message.chat.id, text: "pong")
    end
  rescue StandardError => error
    Rails.logger.error(I18n.t("telegram.errors.processing", error: error.class.name))
  end
end
