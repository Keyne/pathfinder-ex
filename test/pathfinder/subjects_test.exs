defmodule Pathfinder.SubjectsTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Subjects

  test "search finds subjects outside the engineering catalog" do
    assert "Jazz piano" in Subjects.search("jazz")
    assert "World history" in Subjects.search("history")
    refute "PostgreSQL" in Subjects.all()
  end
end
