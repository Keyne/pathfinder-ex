defmodule Pathfinder.LLM.Validator do
  @moduledoc """
  Checks provider JSON against the skill catalog.

  Unknown skill ids are rejected. Explain and suggest answers must
  also stay inside the skill ids on the current path. A skip may be
  an id or an object with skill_id, confidence, and reason. Ids that
  are not on the path are still dropped.
  """

  alias Pathfinder.Book.Expand
  alias Pathfinder.Book.Outline
  alias Pathfinder.Catalog
  alias Pathfinder.LLM.Names
  alias Pathfinder.Topics.Deepen

  @confidences ~w(high medium low)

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

  def validate(%{purpose: :deepen} = request, payload) do
    Deepen.validate(payload, forbidden: request[:forbidden] || [])
  end

  def validate(%{purpose: :book_outline}, payload) do
    case Outline.validate(payload) do
      {:ok, chapters} -> {:ok, %{chapters: chapters}}
      error -> error
    end
  end

  def validate(%{purpose: :book_expand} = request, payload) do
    Expand.validate(payload, level: request[:level], parent: request[:parent] || "")
  end

  def validate(%{purpose: :suggest} = request, payload) when is_map(payload) do
    allowed = MapSet.new(request[:skill_ids] || [])

    with {:ok, skips} <- parse_skip_list(payload["skip"] || []),
         {:ok, order} <- coerce_ids(payload["order"] || []) do
      partition_suggestion(skips, order, allowed, note(payload), order_reason(payload))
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

  defp partition_suggestion(skips, order, allowed, note, order_reason) do
    {skip_ok, skip_bad} = Enum.split_with(skips, &keep_id?(&1.id, allowed))
    {order_ok, order_bad} = Enum.split_with(order, &keep_id?(&1, allowed))
    kept = Enum.uniq_by(skip_ok, & &1.id)
    dropped = Enum.uniq(Enum.map(skip_bad, & &1.id) ++ order_bad)

    if kept == [] and order_ok == [] and dropped != [] do
      {:error, {:unknown_skills, dropped}}
    else
      {:ok, suggestion_data(kept, order_ok, note, order_reason, dropped)}
    end
  end

  defp suggestion_data(skips, order, note, order_reason, dropped) do
    %{
      skip: Enum.map(skips, & &1.id),
      skip_reasons: Map.new(skips, &skip_reason/1),
      order: Enum.uniq(order),
      order_reason: Names.expand(order_reason),
      note: Names.expand(note),
      dropped: dropped
    }
  end

  defp skip_reason(skip) do
    {skip.id, %{confidence: skip.confidence, reason: Names.expand(skip.reason)}}
  end

  defp parse_skip_list(items) when is_list(items) do
    items
    |> Enum.reduce_while({:ok, []}, &accumulate_skip/2)
    |> reverse_skips()
  end

  defp parse_skip_list(_items), do: {:error, :malformed_json}

  defp accumulate_skip(item, {:ok, acc}) do
    case parse_skip_item(item) do
      {:ok, skip} -> {:cont, {:ok, [skip | acc]}}
      :error -> {:halt, {:error, :malformed_json}}
    end
  end

  defp reverse_skips({:ok, acc}), do: {:ok, Enum.reverse(acc)}
  defp reverse_skips(error), do: error

  defp parse_skip_item(%{"skill_id" => id} = item) do
    with {:ok, number} <- coerce_id(id),
         {:ok, confidence} <- optional_confidence(item["confidence"]),
         {:ok, reason} <- optional_text(item["reason"]) do
      {:ok, %{id: number, confidence: confidence, reason: reason}}
    else
      :error -> :error
    end
  end

  defp parse_skip_item(item) when is_map(item), do: :error

  defp parse_skip_item(item) do
    case coerce_id(item) do
      {:ok, number} -> {:ok, %{id: number, confidence: nil, reason: nil}}
      :error -> :error
    end
  end

  defp optional_confidence(nil), do: {:ok, nil}

  defp optional_confidence(value) when is_binary(value) do
    case String.downcase(String.trim(value)) do
      level when level in @confidences -> {:ok, level}
      _other -> {:ok, nil}
    end
  end

  defp optional_confidence(_value), do: :error

  defp optional_text(nil), do: {:ok, nil}

  defp optional_text(text) when is_binary(text) do
    case String.trim(text) do
      "" -> {:ok, nil}
      trimmed -> {:ok, trimmed}
    end
  end

  defp optional_text(_text), do: :error

  defp order_reason(payload) do
    case optional_text(payload["order_reason"]) do
      {:ok, text} -> text
      :error -> nil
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
      text -> {:ok, Names.expand(text)}
    end
  end

  defp coerce_why(_why), do: :error

  defp known(ids) do
    case Enum.reject(ids, &Catalog.known?/1) |> Enum.uniq() do
      [] -> :ok
      unknown -> {:error, {:unknown_skills, unknown}}
    end
  end

  defp note(%{"note" => text}) when is_binary(text), do: Names.expand(text)
  defp note(_payload), do: nil
end
