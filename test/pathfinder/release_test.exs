defmodule Pathfinder.ReleaseTest do
  use ExUnit.Case, async: true

  test "ensure_database_dir! creates nested parent directories" do
    dir = Path.join(System.tmp_dir!(), "pathfinder-release-#{System.unique_integer([:positive])}")
    db = Path.join([dir, "nested", "pathfinder.db"])

    on_exit(fn -> File.rm_rf!(dir) end)

    refute File.dir?(Path.dirname(db))
    assert Pathfinder.Release.ensure_database_dir!(db) == :ok
    assert File.dir?(Path.dirname(db))
  end

  test "ensure_database_dir! ignores in-memory databases" do
    assert Pathfinder.Release.ensure_database_dir!(":memory:") == :ok
    assert Pathfinder.Release.ensure_database_dir!(nil) == :ok
  end
end
