defmodule Pathfinder.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """
  @app :pathfinder

  def migrate do
    load_app()
    ensure_database_dir!()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  @doc """
  Creates the parent directory of the SQLite database file when needed.

  `DATABASE_PATH` may point at a nested path such as `/var/lib/pathfinder/pathfinder.db`.
  """
  def ensure_database_dir!(database \\ nil) do
    database = database || repo_database()

    if database in [nil, "", ":memory:"] do
      :ok
    else
      database
      |> Path.expand()
      |> Path.dirname()
      |> File.mkdir_p!()
    end
  end

  defp repo_database do
    @app
    |> Application.get_env(Pathfinder.Repo, [])
    |> Keyword.get(:database)
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
