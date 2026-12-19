import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/pathfinder start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :pathfinder, PathfinderWeb.Endpoint, server: true
end

config :pathfinder, PathfinderWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# nginx strips this prefix before proxying to Phoenix. Routing stays at "/".
# Unset, empty, and "/" all mean a root deployment.
phx_path =
  case System.get_env("PHX_PATH") do
    nil ->
      "/"

    path ->
      trimmed =
        path
        |> String.trim()
        |> String.trim_leading("/")
        |> String.trim_trailing("/")

      if trimmed == "", do: "/", else: "/" <> trimmed
  end

config :pathfinder, PathfinderWeb.Endpoint, url: [path: phx_path]

# The suite asserts both root and prefixed HTML by changing endpoint config
# in the test process. Ignore a developer PHX_PATH so `mix test` stays at "/".
if config_env() == :test do
  config :pathfinder, PathfinderWeb.Endpoint, url: [path: "/"]
end

to_int = fn value, default ->
  case value do
    nil -> default
    "" -> default
    text -> String.to_integer(text)
  end
end

blank = fn
  nil -> nil
  "" -> nil
  text -> text
end

config :pathfinder, Pathfinder.LLM.Grok,
  api_key: blank.(System.get_env("XAI_API_KEY")),
  model: System.get_env("XAI_MODEL") || "grok-4",
  url: System.get_env("XAI_URL") || "https://api.x.ai/v1/chat/completions",
  timeout_ms: to_int.(System.get_env("XAI_TIMEOUT_MS"), 20_000),
  max_tokens: to_int.(System.get_env("XAI_MAX_TOKENS"), 1_024)

config :pathfinder, Pathfinder.LLM.Ollama,
  url: blank.(System.get_env("OLLAMA_URL")),
  model: System.get_env("OLLAMA_MODEL") || "llama3.2",
  timeout_ms: to_int.(System.get_env("OLLAMA_TIMEOUT_MS"), 60_000),
  max_tokens: to_int.(System.get_env("OLLAMA_MAX_TOKENS"), 1_024)

config :pathfinder, Pathfinder.LLM.CircuitBreaker,
  failure_threshold: to_int.(System.get_env("LLM_FAILURE_THRESHOLD"), 3),
  reset_ms: to_int.(System.get_env("LLM_RESET_MS"), 30_000)

config :pathfinder, Pathfinder.LLM.Retry,
  delay_ms: to_int.(System.get_env("LLM_RETRY_DELAY_MS"), 200)

config :pathfinder, Pathfinder.Wikipedia,
  timeout_ms: to_int.(System.get_env("WIKI_TIMEOUT_MS"), 1_200),
  max_lookups: to_int.(System.get_env("WIKI_MAX_LOOKUPS"), 20)

config :pathfinder, :primary_docs_tenant_slug, blank.(System.get_env("PRIMARY_DOCS_TENANT_SLUG"))

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :pathfinder, PathfinderWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$",
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/pathfinder_web/router\.ex$",
        ~r"lib/pathfinder_web/(controllers|live|components)/.*\.(ex|heex)$"
      ]
    ]
end

if config_env() == :prod do
  database_path =
    System.get_env("DATABASE_PATH") ||
      raise """
      environment variable DATABASE_PATH is missing.
      For example: /etc/pathfinder/pathfinder.db
      """

  config :pathfinder, Pathfinder.Repo,
    database: database_path,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "5")

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  # Default check_origin compares the browser Origin host with PHX_HOST.
  # Override with a comma-separated list, for example:
  #   PHX_CHECK_ORIGIN=https://www.keyne.com.br,https://keyne.com.br
  # Set PHX_CHECK_ORIGIN=false only for a trusted local experiment.
  check_origin =
    case System.get_env("PHX_CHECK_ORIGIN") do
      nil -> true
      "" -> true
      "false" -> false
      origins -> String.split(origins, ",", trim: true)
    end

  config :pathfinder, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :pathfinder, PathfinderWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https", path: phx_path],
    check_origin: check_origin,
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :pathfinder, PathfinderWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :pathfinder, PathfinderWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
