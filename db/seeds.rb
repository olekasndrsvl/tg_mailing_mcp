if Rails.env.development?
  User.find_or_create_by!(telegram_id: 0) do |user|
    user.chat_id = 0
    user.first_name = "Demo"
  end
end
