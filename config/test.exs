import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :pathfinder, Pathfinder.Repo,
  database: Path.expand("../pathfinder_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :pathfinder, PathfinderWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "UwkSbPSA4lNcfDdFzQiNZNkj1qgkVyKagJrDRHHu38LB3lMhjYt+RDM4nyZWb3PG",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Wikipedia lookups stay offline in the suite. Tests pass their own stub.
config :pathfinder, :wikipedia_http, &Pathfinder.Wikipedia.offline/1

# Retry immediately in tests so a 5xx or timeout does not wait.
config :pathfinder, Pathfinder.LLM.Retry, delay_ms: 0

# Keep password hashing cheap in the suite.
config :pbkdf2_elixir, :rounds, 1
