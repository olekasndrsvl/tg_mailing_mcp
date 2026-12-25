# frozen_string_literal: true

token = ENV["TELEGRAM_BOT_TOKEN"].to_s.strip
server = MCP::Server.new(
  name: "mcp_tg",
  title: "Telegram MCP Server",
  version: "0.1.0",
  tools: [PingTool, TelegramSearchUsersTool, TelegramGetUserIdTool, TelegramSendMessageTool],
  server_context: {
    telegram: (Telegram::Bot::Client.new(token) unless token.empty?)
  }
)
transport = MCP::Server::Transports::StreamableHTTPTransport.new(server)

Rails.application.routes.draw do
  mount(transport => "/mcp")
  get "/up", to: "rails/health#show"
end
