"""AI 코치 도구 반복 (가짜 Claude 클라이언트로)."""

from types import SimpleNamespace as NS

from app.services.coach import AnthropicChat, clean_turns


def _resp(stop, *blocks):
    usage = NS(input_tokens=10, output_tokens=5, cache_read_input_tokens=0)
    return NS(stop_reason=stop, content=list(blocks), usage=usage)


class FakeMessages:
    def __init__(self, responses):
        self.responses = list(responses)
        self.calls = []

    async def create(self, **kw):
        self.calls.append(kw)
        return self.responses.pop(0)


async def test_chat_runs_tools_then_answers():
    tool = NS(type="tool_use", id="t1", name="find_food", input={"name": "김밥"})
    msgs = FakeMessages(
        [
            _resp("tool_use", NS(type="text", text="찾아볼게요."), tool),
            _resp("end_turn", NS(type="text", text="김밥 1인분은 **300kcal**예요.")),
        ]
    )
    chat = AnthropicChat("fake", client=NS(messages=msgs))
    asked = []

    async def run_tool(name, args):
        asked.append((name, args))
        return {"foods": [{"name": "김밥", "per_serving": {"kcal": 300}}]}

    r = await chat.chat("sys", [{"role": "user", "content": "김밥 칼로리?"}], [], run_tool)
    assert r.ok and r.text == "김밥 1인분은 **300kcal**예요."
    assert asked == [("find_food", {"name": "김밥"})]
    assert r.tools_used == ["find_food"] and r.input_tokens == 20
    # 두 번째 요청에 도구 결과가 붙어 가요
    last = msgs.calls[1]["messages"][-1]
    assert last["role"] == "user" and last["content"][0]["tool_use_id"] == "t1"


async def test_refusal_is_not_ok():
    msgs = FakeMessages([_resp("refusal")])
    r = await AnthropicChat("fake", client=NS(messages=msgs)).chat("s", [], [], None)
    assert r.status == "refusal" and not r.ok


def test_clean_turns_keeps_recent_and_starts_with_user():
    turns = [("assistant", "안녕")] + [("user", "a" * 2000)] + [("user", "b")]
    out = clean_turns(turns)
    assert [m["role"] for m in out] == ["user"]
    assert len(out[0]["content"]) == 1000 + 2  # 1000자로 자르고 이어 붙여요
