defmodule Pathfinder.Learners do
  @moduledoc """
  Persists a learner: profile, targets, gap edits, progress, and
  the last plan diff.

  The planning modules stay pure. This context is the only code that
  calls `Pathfinder.Repo` for learner state. `current!/0` still finds or
  creates an unowned row for unit tests. Signed-in studios use
  `for_tenant!/1`.
  """

  import Ecto.Query

  alias Pathfinder.Catalog
  alias Pathfinder.Learners.Explanation
  alias Pathfinder.Learners.GapEdit
  alias Pathfinder.Learners.Learner
  alias Pathfinder.Learners.LearnerSkill
  alias Pathfinder.Learners.ProgressMark
  alias Pathfinder.Learners.Target
  alias Pathfinder.Profile
  alias Pathfinder.Repo
  alias Pathfinder.Topics

  @preloads [:skills, :targets, :gap_edits, :marks, :explanations]

  @doc """
  Resets the single learner to Ada's React path.

  JavaScript is already at a working level, so the gap starts at HTML,
  CSS, and React.js. Previous skills, targets, and progress are removed.
  """
  @spec load_demo!() :: Learner.t()
  def load_demo!, do: load_demo!(current!())

  @spec load_demo!(Learner.t()) :: Learner.t()
  def load_demo!(%Learner{} = learner) do
    id = learner.id
    Repo.delete_all(from(row in LearnerSkill, where: row.learner_id == ^id))
    Repo.delete_all(from(row in Target, where: row.learner_id == ^id))
    Repo.delete_all(from(row in GapEdit, where: row.learner_id == ^id))
    Repo.delete_all(from(row in ProgressMark, where: row.learner_id == ^id))
    Repo.delete_all(from(row in Explanation, where: row.learner_id == ^id))

    {:ok, learner} =
      learner
      |> Learner.changeset(%{
        name: "Ada",
        goal_text: "Become a React developer",
        goal_provider: nil,
        goal_note: "Demo path: React.js, with JavaScript already known.",
        explanation_provider: nil,
        path_snapshot: [],
        accepted_order: nil,
        last_diff: nil
      })
      |> Repo.update()
      |> reload()

    {:ok, learner} = upsert_skill(learner, 7, 2, 3)
    {:ok, learner} = put_target(learner, 9)
    learner
  end

  @spec current!() :: Learner.t()
  def current! do
    case Repo.one(from(learner in Learner, order_by: [asc: learner.id], limit: 1)) do
      nil ->
        %Learner{}
        |> Learner.changeset(%{name: "Learner", goal_text: ""})
        |> Repo.insert!()
        |> preload()

      learner ->
        preload(learner)
    end
  end

  @spec for_tenant!(Pathfinder.Accounts.Tenant.t() | pos_integer()) :: Learner.t()
  def for_tenant!(%{id: tenant_id}), do: for_tenant!(tenant_id)

  def for_tenant!(tenant_id) when is_integer(tenant_id) do
    case Repo.get_by(Learner, tenant_id: tenant_id) do
      nil ->
        %Learner{}
        |> Learner.changeset(%{name: "Learner", goal_text: "", tenant_id: tenant_id})
        |> Repo.insert!()
        |> preload()

      learner ->
        preload(learner)
    end
  end

  @spec claim_legacy!(Pathfinder.Accounts.Tenant.t()) :: :ok
  def claim_legacy!(%{id: tenant_id}) do
    unless Repo.get_by(Learner, tenant_id: tenant_id) do
      case Repo.one(
             from(learner in Learner,
               where: is_nil(learner.tenant_id),
               order_by: [asc: learner.id],
               limit: 1
             )
           ) do
        nil ->
          :ok

        learner ->
          learner
          |> Learner.changeset(%{tenant_id: tenant_id})
          |> Repo.update!()
      end
    end

    :ok
  end

  @spec to_profile(Learner.t()) :: Profile.t()
  def to_profile(%Learner{} = learner) do
    {added, removed} =
      Enum.reduce(learner.gap_edits, {MapSet.new(), MapSet.new()}, fn edit, {added, removed} ->
        case edit.action do
          "add" -> {MapSet.put(added, edit.skill_id), removed}
          "remove" -> {added, MapSet.put(removed, edit.skill_id)}
        end
      end)

    %Profile{
      name: learner.name,
      goal_text: learner.goal_text || "",
      skills: Map.new(learner.skills, &{&1.skill_id, %{level: &1.level, years: &1.years}}),
      targets: MapSet.new(learner.targets, & &1.skill_id),
      added: added,
      removed: removed
    }
  end

  @spec done_ids(Learner.t()) :: [Catalog.id()]
  def done_ids(%Learner{} = learner) do
    learner.marks
    |> Enum.filter(&(&1.topic_id in [nil, ""]))
    |> Enum.map(& &1.skill_id)
    |> Enum.uniq()
  end

  @doc "Stored progress keys. An empty topic id means the whole skill is done."
  @spec progress_keys(Learner.t()) :: [{Catalog.id(), String.t()}]
  def progress_keys(%Learner{} = learner) do
    Enum.map(learner.marks, &{&1.skill_id, &1.topic_id || ""})
  end

  @spec explanations_map(Learner.t()) :: %{Catalog.id() => String.t()}
  def explanations_map(%Learner{} = learner) do
    Map.new(learner.explanations, &{&1.skill_id, &1.body})
  end

  @spec update_learner(Learner.t(), map()) :: {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def update_learner(%Learner{} = learner, attrs) do
    learner
    |> Learner.changeset(attrs)
    |> Repo.update()
    |> reload()
  end

  @spec upsert_skill(Learner.t(), Catalog.id(), integer(), integer()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def upsert_skill(%Learner{} = learner, skill_id, level, years) do
    attrs = %{learner_id: learner.id, skill_id: skill_id, level: level, years: years}

    case Repo.get_by(LearnerSkill, learner_id: learner.id, skill_id: skill_id) do
      nil -> %LearnerSkill{}
      existing -> existing
    end
    |> LearnerSkill.changeset(attrs)
    |> Repo.insert_or_update()
    |> refresh(learner)
  end

  @spec delete_skill(Learner.t(), Catalog.id()) :: {:ok, Learner.t()}
  def delete_skill(%Learner{} = learner, skill_id) do
    Repo.delete_all(
      from(skill in LearnerSkill,
        where: skill.learner_id == ^learner.id and skill.skill_id == ^skill_id
      )
    )

    {:ok, get!(learner.id)}
  end

  @spec put_target(Learner.t(), Catalog.id()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def put_target(%Learner{} = learner, skill_id) do
    case Repo.get_by(Target, learner_id: learner.id, skill_id: skill_id) do
      nil -> %Target{}
      existing -> existing
    end
    |> Target.changeset(%{learner_id: learner.id, skill_id: skill_id})
    |> Repo.insert_or_update()
    |> refresh(learner)
  end

  @spec drop_target(Learner.t(), Catalog.id()) :: {:ok, Learner.t()}
  def drop_target(%Learner{} = learner, skill_id) do
    Repo.delete_all(
      from(target in Target,
        where: target.learner_id == ^learner.id and target.skill_id == ^skill_id
      )
    )

    {:ok, get!(learner.id)}
  end

  @doc "Replace targets, and drop gap edits and explanations from the previous goal."
  @spec replace_targets(Learner.t(), [Catalog.id()]) ::
          {:ok, Learner.t()} | {:error, term()}
  def replace_targets(%Learner{} = learner, skill_ids) when is_list(skill_ids) do
    with {:ok, _profile} <- Profile.replace_targets(to_profile(learner), skill_ids) do
      Repo.transaction(fn -> rewrite_targets(learner.id, skill_ids) end)
    end
  end

  defp rewrite_targets(learner_id, skill_ids) do
    Repo.delete_all(from(target in Target, where: target.learner_id == ^learner_id))
    Repo.delete_all(from(edit in GapEdit, where: edit.learner_id == ^learner_id))
    Repo.delete_all(from(row in Explanation, where: row.learner_id == ^learner_id))
    Enum.each(Enum.uniq(skill_ids), &insert_target!(learner_id, &1))
    get!(learner_id)
  end

  defp insert_target!(learner_id, skill_id) do
    result =
      %Target{}
      |> Target.changeset(%{learner_id: learner_id, skill_id: skill_id})
      |> Repo.insert()

    case result do
      {:ok, _target} -> :ok
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  @spec include_skill(Learner.t(), Catalog.id()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def include_skill(%Learner{} = learner, skill_id) do
    upsert_edit(learner, skill_id, "add")
  end

  @spec exclude_skill(Learner.t(), Catalog.id()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def exclude_skill(%Learner{} = learner, skill_id) do
    upsert_edit(learner, skill_id, "remove")
  end

  @spec mark_done(Learner.t(), Catalog.id()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def mark_done(%Learner{} = learner, skill_id) do
    learner
    |> replace_skill_marks(skill_id, [""])
    |> refresh_result(learner)
  end

  @spec mark_topic(Learner.t(), Catalog.id(), String.t()) ::
          {:ok, Learner.t()} | {:error, :unknown_topic | Ecto.Changeset.t()}
  def mark_topic(%Learner{} = learner, skill_id, topic_id) when is_binary(topic_id) do
    cond do
      topic_id not in Topics.task_keys(skill_id) ->
        {:error, :unknown_topic}

      whole_skill?(learner, skill_id) ->
        {:ok, learner}

      true ->
        learner
        |> insert_topic(skill_id, topic_id)
        |> refresh_result(learner)
    end
  end

  @spec unmark(Learner.t(), Catalog.id()) :: {:ok, Learner.t()}
  def unmark(%Learner{} = learner, skill_id) do
    delete_skill_marks(learner.id, skill_id)
    {:ok, get!(learner.id)}
  end

  @spec unmark_topic(Learner.t(), Catalog.id(), String.t()) ::
          {:ok, Learner.t()} | {:error, term()}
  def unmark_topic(%Learner{} = learner, skill_id, topic_id) when is_binary(topic_id) do
    if whole_skill?(learner, skill_id) do
      keys = Topics.task_keys(skill_id) -- [topic_id]

      learner
      |> replace_skill_marks(skill_id, keys)
      |> refresh_result(learner)
    else
      delete_topic(learner.id, skill_id, topic_id)
      {:ok, get!(learner.id)}
    end
  end

  @spec save_plan(Learner.t(), [Catalog.id()], map()) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def save_plan(%Learner{} = learner, skill_ids, diff) when is_list(skill_ids) do
    learner
    |> Learner.changeset(%{path_snapshot: skill_ids, last_diff: diff_payload(diff)})
    |> Repo.update()
    |> reload()
  end

  @spec save_order(Learner.t(), [Catalog.id()]) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def save_order(%Learner{} = learner, order) when is_list(order) do
    diff = Pathfinder.Progress.diff(learner.path_snapshot || [], order)

    learner
    |> Learner.changeset(%{
      accepted_order: order,
      path_snapshot: order,
      last_diff: diff_payload(diff)
    })
    |> Repo.update()
    |> reload()
  end

  @spec clear_order(Learner.t()) :: {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def clear_order(%Learner{} = learner) do
    learner
    |> Learner.changeset(%{accepted_order: nil})
    |> Repo.update()
    |> reload()
  end

  @spec set_goal_provider(Learner.t(), atom() | String.t(), String.t() | nil) ::
          {:ok, Learner.t()} | {:error, Ecto.Changeset.t()}
  def set_goal_provider(%Learner{} = learner, provider, note) do
    learner
    |> Learner.changeset(%{goal_provider: to_string(provider), goal_note: note})
    |> Repo.update()
    |> reload()
  end

  @spec replace_explanations(Learner.t(), %{Catalog.id() => String.t()}, atom() | String.t()) ::
          {:ok, Learner.t()} | {:error, term()}
  def replace_explanations(%Learner{} = learner, reasons, provider) when is_map(reasons) do
    Repo.transaction(fn -> write_explanations(learner, reasons, provider) end)
  end

  defp write_explanations(learner, reasons, provider) do
    Repo.delete_all(from(row in Explanation, where: row.learner_id == ^learner.id))
    Enum.each(reasons, &insert_explanation!(learner.id, &1))

    learner
    |> Learner.changeset(%{explanation_provider: to_string(provider)})
    |> Repo.update!()

    get!(learner.id)
  end

  defp insert_explanation!(learner_id, {skill_id, body}) do
    result =
      %Explanation{}
      |> Explanation.changeset(%{learner_id: learner_id, skill_id: skill_id, body: body})
      |> Repo.insert()

    case result do
      {:ok, _row} -> :ok
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp upsert_edit(learner, skill_id, action) do
    case Repo.get_by(GapEdit, learner_id: learner.id, skill_id: skill_id) do
      nil -> %GapEdit{}
      existing -> existing
    end
    |> GapEdit.changeset(%{learner_id: learner.id, skill_id: skill_id, action: action})
    |> Repo.insert_or_update()
    |> refresh(learner)
  end

  defp diff_payload(diff) do
    %{
      "added" => value(diff, :added, "added", []),
      "removed" => value(diff, :removed, "removed", []),
      "order_changed" => value(diff, :order_changed, "order_changed", false),
      "unchanged" => value(diff, :unchanged, "unchanged", false)
    }
  end

  defp value(diff, atom_key, string_key, default) do
    Map.get(diff, atom_key, Map.get(diff, string_key, default))
  end

  defp replace_skill_marks(learner, skill_id, topic_ids) do
    Repo.transaction(fn ->
      delete_skill_marks(learner.id, skill_id)
      Enum.each(topic_ids, &insert_mark!(learner.id, skill_id, &1))
    end)
  end

  defp insert_mark!(learner_id, skill_id, topic_id) do
    result =
      %ProgressMark{}
      |> ProgressMark.changeset(%{
        learner_id: learner_id,
        skill_id: skill_id,
        topic_id: topic_id
      })
      |> Repo.insert()

    case result do
      {:ok, _row} -> :ok
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp insert_topic(learner, skill_id, topic_id) do
    %ProgressMark{}
    |> ProgressMark.changeset(%{
      learner_id: learner.id,
      skill_id: skill_id,
      topic_id: topic_id
    })
    |> Repo.insert()
  end

  defp whole_skill?(learner, skill_id) do
    Enum.any?(learner.marks, &(&1.skill_id == skill_id and &1.topic_id in [nil, ""]))
  end

  defp delete_skill_marks(learner_id, skill_id) do
    Repo.delete_all(
      from(mark in ProgressMark,
        where: mark.learner_id == ^learner_id and mark.skill_id == ^skill_id
      )
    )
  end

  defp delete_topic(learner_id, skill_id, topic_id) do
    Repo.delete_all(
      from(mark in ProgressMark,
        where:
          mark.learner_id == ^learner_id and mark.skill_id == ^skill_id and
            mark.topic_id == ^topic_id
      )
    )
  end

  defp refresh_result({:ok, _row}, %Learner{id: id}), do: {:ok, get!(id)}
  defp refresh_result({:error, reason}, _learner), do: {:error, reason}

  defp get!(id) do
    Learner |> Repo.get!(id) |> preload()
  end

  defp preload(learner), do: Repo.preload(learner, @preloads)

  defp reload({:ok, %Learner{id: id}}), do: {:ok, get!(id)}
  defp reload({:error, reason}), do: {:error, reason}

  defp refresh({:ok, _row}, %Learner{id: id}), do: {:ok, get!(id)}
  defp refresh({:error, reason}, _learner), do: {:error, reason}
end
