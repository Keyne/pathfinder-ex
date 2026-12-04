defmodule Pathfinder.GapTest do
  use ExUnit.Case, async: true

  alias Pathfinder.Gap
  alias Pathfinder.Graph
  alias Pathfinder.Profile

  setup do
    {:ok, graph: Graph.default()}
  end

  test "a React.js goal pulls unmet prerequisites into the gap", %{graph: graph} do
    profile = target!(9)
    gap = Gap.analyze(profile, graph)

    assert gap.missing == MapSet.new([9, 7, 21, 22])
  end

  test "a working level satisfies a skill, a beginner level does not", %{graph: graph} do
    {:ok, beginner} = Profile.put_skill(target!(9), 7, 1, 0)
    assert MapSet.member?(Gap.analyze(beginner, graph).missing, 7)

    {:ok, working} = Profile.put_skill(target!(9), 7, 2, 1)
    gap = Gap.analyze(working, graph)
    refute MapSet.member?(gap.missing, 7)
    assert MapSet.member?(gap.missing, 21)
    assert MapSet.member?(gap.missing, 9)
  end

  test "removing a prerequisite drops it even when a later skill needs it", %{graph: graph} do
    {:ok, profile} = Gap.exclude(target!(9), 21)
    gap = Gap.analyze(profile, graph)

    refute MapSet.member?(gap.missing, 21)
    assert MapSet.subset?(MapSet.new([22, 7, 9]), gap.missing)
  end

  test "including a skill adds it and its unmet prerequisites", %{graph: graph} do
    {:ok, profile} = Gap.include(%Profile{}, 13)
    gap = Gap.analyze(profile, graph)

    assert MapSet.member?(gap.missing, 13)
    assert MapSet.member?(gap.missing, 204)
  end

  test "including a removed skill puts it back", %{graph: graph} do
    {:ok, removed} = Gap.exclude(target!(9), 22)
    {:ok, restored} = Gap.include(removed, 22)

    assert MapSet.member?(Gap.analyze(restored, graph).missing, 22)
    assert MapSet.member?(restored.added, 22)
    refute MapSet.member?(restored.removed, 22)
  end

  test "unknown skills are rejected" do
    assert {:error, :unknown_skill} = Profile.put_skill(%Profile{}, 999_999, 2, 0)
    assert {:error, :unknown_skill} = Profile.put_target(%Profile{}, 999_999)
    assert {:error, :invalid_level} = Profile.put_skill(%Profile{}, 9, 9, 0)
    assert {:error, :invalid_years} = Profile.put_skill(%Profile{}, 9, 2, -1)
    assert {:error, :unknown_skill} = Gap.include(%Profile{}, 999_999)
    assert {:error, {:unknown_skills, [999_999]}} = Profile.replace_targets(%Profile{}, [999_999])
  end

  test "replacing targets clears manual gap edits", %{graph: graph} do
    {:ok, edited} = Gap.exclude(target!(9), 21)
    {:ok, replaced} = Profile.replace_targets(edited, [14])
    gap = Gap.analyze(replaced, graph)

    assert replaced.removed == MapSet.new()
    assert gap.missing == MapSet.new([14, 92])
  end

  defp target!(id) do
    {:ok, profile} = Profile.put_target(%Profile{}, id)
    profile
  end
end
