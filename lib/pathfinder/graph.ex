defmodule Pathfinder.Graph do
  @moduledoc """
  Prerequisite DAG over the skill catalog.

  Edges come from `priv/prereqs.json`. They are learning prerequisites,
  not the taxonomy `parent_id` on a skill. Building the graph checks
  that every id is known, every catalog skill is present, hours are
  positive, and the edges do not cycle.
  """

  alias Pathfinder.Catalog
  alias Pathfinder.Graph.Default

  @type id :: Catalog.id()
  @type t :: %__MODULE__{requires: %{id() => [id()]}, hours: %{id() => pos_integer()}}

  defstruct requires: %{}, hours: %{}

  @spec build(map(), keyword()) :: {:ok, t()} | {:error, term()}
  def build(raw, opts \\ []) when is_map(raw) do
    known = Keyword.get(opts, :known_ids, Catalog.ids())
    require_total = Keyword.get(opts, :require_total, true)

    with {:ok, entries} <- normalize(raw),
         :ok <- unique_ids(entries),
         :ok <- known_entries(entries, known),
         :ok <- known_requirements(entries),
         :ok <- total_coverage(entries, known, require_total),
         :ok <- positive_hours(entries),
         :ok <- assert_acyclic(entries) do
      graph = %__MODULE__{
        requires: Map.new(entries, &{&1.id, &1.requires}),
        hours: Map.new(entries, &{&1.id, &1.hours})
      }

      {:ok, graph}
    end
  end

  @spec build!(map(), keyword()) :: t()
  def build!(raw, opts \\ []) do
    case build(raw, opts) do
      {:ok, graph} ->
        graph

      {:error, reason} ->
        raise ArgumentError, "invalid prerequisite graph: #{inspect(reason)}"
    end
  end

  @spec requires(t(), id()) :: [id()]
  def requires(%__MODULE__{} = graph, id), do: Map.get(graph.requires, id, [])

  @spec hours(t(), id()) :: pos_integer()
  def hours(%__MODULE__{} = graph, id), do: Map.fetch!(graph.hours, id)

  @doc "Skill ids plus every transitive prerequisite."
  @spec closure(t(), Enumerable.t()) :: MapSet.t(id())
  def closure(%__MODULE__{} = graph, ids) do
    Enum.reduce(ids, MapSet.new(), fn id, seen -> expand(graph, id, seen) end)
  end

  @doc """
  Kahn topological order of `ids`.

  Prerequisites come first. Ties break by skill name, then id.
  """
  @spec topo_sort(t(), Enumerable.t()) :: {:ok, [id()]} | {:error, :cycle}
  def topo_sort(%__MODULE__{} = graph, ids) do
    ids =
      ids
      |> Enum.filter(&Map.has_key?(graph.requires, &1))
      |> Enum.uniq()

    id_set = MapSet.new(ids)

    remaining =
      Map.new(ids, fn id ->
        reqs =
          graph
          |> requires(id)
          |> Enum.filter(&MapSet.member?(id_set, &1))
          |> MapSet.new()

        {id, reqs}
      end)

    kahn(remaining, [])
  end

  @doc "The validated graph compiled from `priv/prereqs.json`."
  @spec default() :: t()
  def default, do: Default.get()

  defp normalize(%{"skills" => skills}) when is_list(skills) do
    entries = Enum.map(skills, &normalize_entry/1)

    if Enum.any?(entries, &(&1 == :invalid)) do
      {:error, :invalid_shape}
    else
      {:ok, entries}
    end
  end

  defp normalize(_raw), do: {:error, :invalid_shape}

  defp normalize_entry(%{"id" => id, "requires" => reqs, "hours" => hours})
       when is_integer(id) and is_list(reqs) and is_integer(hours) do
    if Enum.all?(reqs, &is_integer/1) do
      %{id: id, requires: Enum.uniq(reqs), hours: hours}
    else
      :invalid
    end
  end

  defp normalize_entry(_entry), do: :invalid

  defp unique_ids(entries) do
    dupes =
      entries
      |> Enum.frequencies_by(& &1.id)
      |> Enum.filter(fn {_id, count} -> count > 1 end)
      |> Enum.map(fn {id, _count} -> id end)
      |> Enum.sort()

    case dupes do
      [] -> :ok
      ids -> {:error, {:duplicate_skills, ids}}
    end
  end

  defp known_entries(entries, known) do
    unknown =
      entries
      |> Enum.reject(&MapSet.member?(known, &1.id))
      |> Enum.map(& &1.id)
      |> Enum.sort()

    case unknown do
      [] -> :ok
      ids -> {:error, {:unknown_skills, ids}}
    end
  end

  defp known_requirements(entries) do
    present = MapSet.new(entries, & &1.id)
    missing = Enum.flat_map(entries, &missing_requirements(&1, present))

    case missing do
      [] -> :ok
      pairs -> {:error, {:unknown_requirements, pairs}}
    end
  end

  defp missing_requirements(entry, present) do
    Enum.flat_map(entry.requires, fn req ->
      if MapSet.member?(present, req), do: [], else: [{entry.id, req}]
    end)
  end

  defp total_coverage(_entries, _known, false), do: :ok

  defp total_coverage(entries, known, true) do
    missing =
      known
      |> MapSet.difference(MapSet.new(entries, & &1.id))
      |> MapSet.to_list()
      |> Enum.sort()

    case missing do
      [] -> :ok
      ids -> {:error, {:missing_skills, ids}}
    end
  end

  defp positive_hours(entries) do
    case Enum.find(entries, &(&1.hours < 1)) do
      nil -> :ok
      entry -> {:error, {:invalid_hours, entry.id}}
    end
  end

  defp assert_acyclic(entries) do
    requires = Map.new(entries, &{&1.id, &1.requires})

    Enum.reduce_while(Map.keys(requires), {:ok, %{}}, fn id, {:ok, colors} ->
      case dfs(id, requires, colors) do
        {:ok, colors} -> {:cont, {:ok, colors}}
        {:cycle, _id} -> {:halt, {:error, :cycle}}
      end
    end)
    |> case do
      {:ok, _colors} -> :ok
      {:error, :cycle} = error -> error
    end
  end

  defp dfs(id, requires, colors) do
    case Map.get(colors, id, :white) do
      :black -> {:ok, colors}
      :gray -> {:cycle, id}
      :white -> visit(id, requires, Map.put(colors, id, :gray))
    end
  end

  defp visit(id, requires, colors) do
    deps = Map.get(requires, id, [])

    case Enum.reduce_while(deps, {:ok, colors}, &visit_dep(&1, requires, &2)) do
      {:ok, colors} -> {:ok, Map.put(colors, id, :black)}
      error -> error
    end
  end

  defp visit_dep(dep, requires, {:ok, colors}) do
    case dfs(dep, requires, colors) do
      {:ok, colors} -> {:cont, {:ok, colors}}
      error -> {:halt, error}
    end
  end

  defp expand(%__MODULE__{} = graph, id, seen) do
    cond do
      MapSet.member?(seen, id) ->
        seen

      not Map.has_key?(graph.requires, id) ->
        seen

      true ->
        seen = MapSet.put(seen, id)

        Enum.reduce(requires(graph, id), seen, fn req, acc ->
          expand(graph, req, acc)
        end)
    end
  end

  defp kahn(remaining, acc) when map_size(remaining) == 0, do: {:ok, Enum.reverse(acc)}

  defp kahn(remaining, acc) do
    case ready_ids(remaining) do
      [] ->
        {:error, :cycle}

      [next | _] ->
        remaining =
          remaining
          |> Map.delete(next)
          |> Map.new(fn {id, reqs} -> {id, MapSet.delete(reqs, next)} end)

        kahn(remaining, [next | acc])
    end
  end

  defp ready_ids(remaining) do
    remaining
    |> Enum.filter(fn {_id, reqs} -> MapSet.size(reqs) == 0 end)
    |> Enum.map(fn {id, _reqs} -> id end)
    |> Enum.sort_by(fn id -> {Catalog.name(id) || "", id} end)
  end
end

defmodule Pathfinder.Graph.Default do
  @moduledoc false

  @path Path.expand("../../priv/prereqs.json", __DIR__)
  @external_resource @path
  @raw @path |> File.read!() |> Jason.decode!()
  @graph Pathfinder.Graph.build!(@raw)

  @spec get() :: Pathfinder.Graph.t()
  def get, do: @graph
end
