# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
ENV["TELEGRAM_BOT_TOKEN"] = "test-token"
require_relative "../config/environment"
require "rails/test_help"
require "rack/mock"

class McpTest < ActiveSupport::TestCase
  def test_localized_errors
    register("alice")
    { ru: ["ID чата не указан", "ID чата уже используется", "Задайте"],
      en: ["Chat ID can't be blank", "Chat ID has already been taken", "Set"] }.each do |locale, (blank, taken, token)|
      I18n.with_locale(locale) do
        [[:missing_token, token], [:unregistered, nil], [:rejected, nil], [:unconfirmed, nil], [:private_chat, nil]].each do |key, prefix|
          translation = I18n.t!("telegram.errors.#{key}", fallback: false)
          assert translation.start_with?(prefix) if prefix
        end
        response = TelegramSendMessageTool.call(user_id: 1, text: "hello", server_context: {})
        assert response.error?
        assert_equal I18n.t!("telegram.errors.missing_token"), response.content.first[:text]

        user = User.new
        refute user.valid?
        assert_includes user.errors.full_messages, blank
        user.chat_id = 123
        refute user.valid?
        assert_includes user.errors.full_messages, taken
      end
    end
  end

  def test_registration_updates_existing_user
    user = register("alice")
    updated = register("alice_new")
    assert_equal user.id, updated.id
    assert_equal "alice_new", user.reload.username
    assert_equal 123, user.chat_id
    assert_equal 5_000_000_001, user.telegram_id
  end

  def test_recipient_search
    User.create!(telegram_id: 0, chat_id: 0, first_name: "Demo")
    anna = User.create!(telegram_id: 11, chat_id: 11, username: "a_b", first_name: "Анна", last_name: "Иванова")
    other = User.create!(telegram_id: 12, chat_id: 12, username: "axb", first_name: "Анна", last_name: "Петрова")
    page = TelegramSearchUsersTool.call(page: 2, per_page: 1).structured_content
    assert_equal 2, page[:total]
    assert_equal 2, page[:total_pages]
    assert_equal [other.id], page[:users].pluck(:user_id)
    assert_empty TelegramSearchUsersTool.call(page: 3, per_page: 1).structured_content[:users]
    [{ query: "иван АННА" }, { username: "@A_B" }, { first_name: "ан", last_name: "ИВАН" }].each do |filters|
      matches = TelegramSearchUsersTool.call(**filters).structured_content[:users]
      assert_equal [anna.id], matches.pluck(:user_id)
    end
    assert_empty TelegramSearchUsersTool.call(query: "%").structured_content[:users]
  end

  def test_username_must_be_unique_and_exact
    register("alice")
    assert TelegramGetUserIdTool.call(username: "ali").error?
    User.create!(telegram_id: 12, chat_id: 12, username: "ALICE")
    %i[ru en].each do |locale|
      I18n.with_locale(locale) do
        { "@alice" => :ambiguous_username, "missing" => :username_not_found }.each do |name, key|
          response = TelegramGetUserIdTool.call(username: name)
          assert response.error?
          assert_equal I18n.t!("telegram.errors.#{key}", fallback: false), response.content.first[:text]
        end
      end
    end
  end

  def test_telegram_tool_over_mcp
    user = register("alice")
    @client = Rack::MockRequest.new(Rails.application)
    @headers = {
      "HTTP_HOST" => "localhost",
      "CONTENT_TYPE" => "application/json",
      "HTTP_ACCEPT" => "application/json, text/event-stream"
    }
    init = post("initialize", 1, protocolVersion: "2025-11-25", capabilities: {},
                                clientInfo: { name: "test", version: "1" })
    assert_equal 200, init.status, init.body
    @headers["HTTP_MCP_SESSION_ID"] = init["mcp-session-id"]
    refute_nil @headers["HTTP_MCP_SESSION_ID"]
    assert_equal 202, post("notifications/initialized", nil).status
    tools = result(post("tools/list", 2)).fetch("tools")
    assert_includes tools.pluck("name"), "telegram_send_message"
    assert_includes tools.pluck("name"), "telegram_search_users"
    assert_includes tools.pluck("name"), "telegram_get_user_id"
    listing = result(post("tools/call", 5, name: "telegram_search_users", arguments: {}))
    entry = listing.fetch("structuredContent").fetch("users").first
    assert_equal %w[first_name last_name user_id username], entry.keys.sort
    lookup = result(post("tools/call", 6, name: "telegram_get_user_id", arguments: { username: "@#{entry.fetch('username').upcase}" }))
    user_id = lookup.fetch("structuredContent").fetch("user_id")
    assert_equal user.id, user_id

    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      stub.post("/bottest-token/sendMessage") do |env|
        assert_equal({ "chat_id" => "123", "text" => "hello" }, URI.decode_www_form(env.body).to_h)
        [200, {}, JSON.generate(ok: true, result: { message_id: 42, date: 1, chat: { id: 123, type: "private" } })]
      end
    end
    original = Telegram::Bot.configuration.adapter
    Telegram::Bot.configuration.adapter = Class.new(Faraday::Adapter::Test) do
      define_method(:initialize) { |app| super(app, stubs) }
    end
    missing = result(post("tools/call", 3, name: "telegram_send_message", arguments: { user_id: user.id + 100_000, text: "hello" }))
    assert missing.fetch("isError")
    response = result(post("tools/call", 4, name: "telegram_send_message", arguments: { user_id:, text: "hello" }))
    refute response.fetch("isError"), response.inspect
    assert_includes response.dig("content", 0, "text"), "42"
    stubs.verify_stubbed_calls
    assert_equal 200, @client.delete("/mcp", @headers).status
  ensure
    Telegram::Bot.configuration.adapter = original if original
  end

  private

  def register(username)
    message = Telegram::Bot::Types::Message.new(
      message_id: 1, date: 1, text: "/start", chat: { id: 123, type: "private" },
      from: { id: 5_000_000_001, is_bot: false, first_name: "Alice", username: username }
    )
    User.register_from_telegram!(message)
  end

  def post(method, id, params = {})
    payload = { jsonrpc: "2.0", method: method, id: id, params: params }.compact
    @client.post("/mcp", @headers.merge(input: JSON.generate(payload)))
  end

  def result(response)
    line = response.body.lines.find { |value| value.start_with?("data:") }
    assert line, response.body
    JSON.parse(line.delete_prefix("data:")).fetch("result")
  end
end

