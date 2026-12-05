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
        with {:ok, ids} <- coerce_ids(ids),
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

    with {:ok, skip} <- coerce_ids(payload["skip"] || []),
         {:ok, order} <- coerce_ids(payload["order"] || []) do
      partition_suggestion(skip, order, allowed, note(payload))
    end
  end

  def validate(_request, _payload), do: {:error, :malformed_json}

  defp parse_steps([], _allowed, reasons), do: {:ok, %{reasons: reasons}}

  defp parse_steps([step | rest], allowed, reasons) when is_map(step) do
    case classify_step(step, allowed) do
      {:ok, id, why} -> parse_steps(rest, allowed, Map.put(reasons, id, why))
      {:error, reason} -> {:error, reason}
    end
  end

  defp parse_steps(_steps, _allowed, _reasons), do: {:error, :malformed_json}

  defp classify_step(step, allowed) do
    with {:ok, id} <- coerce_id(step["skill_id"]),
         {:ok, why} <- coerce_why(step["why"]) do
      step_status(id, why, allowed)
    else
      :error -> {:error, :malformed_json}
    end
  end

  defp step_status(id, why, allowed) do
    cond do
      not Catalog.known?(id) -> {:error, {:unknown_skills, [id]}}
      not MapSet.member?(allowed, id) -> {:error, {:skills_not_on_path, [id]}}
      true -> {:ok, id, why}
    end
  end

  defp partition_suggestion(skip, order, allowed, note) do
    {skip_ok, skip_bad} = Enum.split_with(skip, &keep_id?(&1, allowed))
    {order_ok, order_bad} = Enum.split_with(order, &keep_id?(&1, allowed))
    dropped = Enum.uniq(skip_bad ++ order_bad)

    if skip_ok == [] and order_ok == [] and dropped != [] do
      {:error, {:unknown_skills, dropped}}
    else
      {:ok,
       %{
         skip: Enum.uniq(skip_ok),
         order: Enum.uniq(order_ok),
         note: note,
         dropped: dropped
       }}
    end
  end

  defp keep_id?(id, allowed) do
    Catalog.known?(id) and MapSet.member?(allowed, id)
  end

  defp coerce_ids(ids) do
    Enum.reduce_while(ids, {:ok, []}, fn id, {:ok, acc} ->
      case coerce_id(id) do
        {:ok, number} -> {:cont, {:ok, [number | acc]}}
        :error -> {:halt, {:error, :malformed_json}}
      end
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end
  end

  defp coerce_id(id) when is_integer(id), do: {:ok, id}

  defp coerce_id(id) when is_float(id) do
    if id == trunc(id), do: {:ok, trunc(id)}, else: :error
  end

  defp coerce_id(id) when is_binary(id) do
    case Integer.parse(String.trim(id)) do
      {number, ""} -> {:ok, number}
      _ -> :error
    end
  end

  defp coerce_id(_id), do: :error

  defp coerce_why(why) when is_binary(why) do
    case String.trim(why) do
      "" -> :error
      text -> {:ok, text}
    end
  end

  defp coerce_why(_why), do: :error

  defp known(ids) do
    case Enum.reject(ids, &Catalog.known?/1) |> Enum.uniq() do
      [] -> :ok
      unknown -> {:error, {:unknown_skills, unknown}}
    end
  end

  defp note(%{"note" => text}) when is_binary(text), do: text
  defp note(_payload), do: nil
end
