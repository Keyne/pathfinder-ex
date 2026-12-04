defmodule Pathfinder.LLM.Validator do
  @moduledoc """
  Checks provider JSON against the skill catalog.

  Unknown skill ids are rejected. Explain and suggest answers must
  also stay inside the skill ids on the current path.
  """

  alias Pathfinder.Catalog

  @spec validate(Pathfinder.LLM.request(), term()) :: {:ok, map()} | {:error, term()}
  def validate(%{purpose: :resolve_goal}, payload) when is_map(payload) do
    case payload["skill_ids"] do
      ids when is_list(ids) and ids != [] ->
        with :ok <- integers(ids),
             :ok <- known(ids) do
          {:ok, %{skill_ids: Enum.uniq(ids), note: note(payload)}}
        end

      [] ->
        {:error, :empty_skills}

      _ ->
        {:error, :malformed_json}
    end
  end

  def validate(%{purpose: :explain_steps} = request, payload) when is_map(payload) do
    allowed = MapSet.new(request[:skill_ids] || [])

    case payload["steps"] do
      steps when is_list(steps) -> parse_steps(steps, allowed, %{})
      _ -> {:error, :malformed_json}
    end
  end

  def validate(%{purpose: :suggest} = request, payload) when is_map(payload) do
    allowed = MapSet.new(request[:skill_ids] || [])

    with {:ok, skip} <- id_list(payload["skip"] || [], allowed),
         {:ok, order} <- id_list(payload["order"] || [], allowed) do
      {:ok, %{skip: skip, order: order, note: note(payload)}}
    end
  end

  def validate(_request, _payload), do: {:error, :malformed_json}

  defp parse_steps([], _allowed, reasons), do: {:ok, %{reasons: reasons}}

  defp parse_steps([%{"skill_id" => id, "why" => why} | rest], allowed, reasons)
       when is_integer(id) and is_binary(why) do
    cond do
      not Catalog.known?(id) ->
        {:error, {:unknown_skills, [id]}}

      not MapSet.member?(allowed, id) ->
        {:error, {:skills_not_on_path, [id]}}

      String.trim(why) == "" ->
        {:error, :malformed_json}

      true ->
        parse_steps(rest, allowed, Map.put(reasons, id, String.trim(why)))
    end
  end

  defp parse_steps(_steps, _allowed, _reasons), do: {:error, :malformed_json}

  defp id_list(ids, allowed) when is_list(ids) do
    with :ok <- integers(ids),
         :ok <- known(ids),
         :ok <- on_path(ids, allowed) do
      {:ok, Enum.uniq(ids)}
    end
  end

  defp id_list(_ids, _allowed), do: {:error, :malformed_json}

  defp integers(ids) do
    if Enum.all?(ids, &is_integer/1), do: :ok, else: {:error, :malformed_json}
  end

  defp known(ids) do
    case Enum.reject(ids, &Catalog.known?/1) |> Enum.uniq() do
      [] -> :ok
      unknown -> {:error, {:unknown_skills, unknown}}
    end
  end

  defp on_path(ids, allowed) do
    case Enum.reject(ids, &MapSet.member?(allowed, &1)) |> Enum.uniq() do
      [] -> :ok
      outside -> {:error, {:skills_not_on_path, outside}}
    end
  end

  defp note(%{"note" => text}) when is_binary(text), do: text
  defp note(_payload), do: nil
end
