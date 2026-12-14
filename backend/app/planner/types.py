"""엔진이 주고받는 값들."""

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Macros:
    kcal: float = 0.0
    protein: float = 0.0
    carb: float = 0.0
    fat: float = 0.0

    def __add__(self, other: "Macros") -> "Macros":
        return Macros(
            self.kcal + other.kcal,
            self.protein + other.protein,
            self.carb + other.carb,
            self.fat + other.fat,
        )

    def scaled(self, factor: float) -> "Macros":
        return Macros(
            self.kcal * factor, self.protein * factor, self.carb * factor, self.fat * factor
        )

    def rounded(self) -> "Macros":
        return Macros(
            round(self.kcal, 1), round(self.protein, 1), round(self.carb, 1), round(self.fat, 1)
        )


# 하루 목표도 같은 네 숫자예요.
Targets = Macros


@dataclass(frozen=True)
class Dish:
    """검수된 메뉴 1개. 영양은 1인분 기준이에요."""

    id: int
    name: str
    slot_role: str
    per_serving: Macros
    portion_min: float = 0.5
    portion_max: float = 1.5
    cuisine: str = "korean"
    food_ids: frozenset[int] = frozenset()
    allergens: frozenset[str] = frozenset()
    tags: frozenset[str] = frozenset()
    # AI 카탈로그에 보여 줄 주재료 이름 (많이 들어가는 순, 양념 제외)
    main_foods: tuple[str, ...] = ()
    # 1인분 무게(g). 화면에 양(g)을 보여 줄 때 써요.
    serving_g: float | None = None


@dataclass
class PlanItem:
    dish: Dish
    portion: float = 1.0
    # True면 양을 바꾸지 않아요 (고정한 끼니, 먹은 걸로 고친 끼니).
    fixed: bool = False

    @property
    def macros(self) -> Macros:
        return self.dish.per_serving.scaled(self.portion)


@dataclass
class PlanMeal:
    slot_index: int
    label: str
    kcal_share: float
    items: list[PlanItem] = field(default_factory=list)
    # planned / locked / eaten / skipped
    state: str = "planned"

    @property
    def macros(self) -> Macros:
        total = Macros()
        for item in self.items:
            total = total + item.macros
        return total


@dataclass
class PlanDay:
    meals: list[PlanMeal]
    targets: Targets
    within_tolerance: bool = False

    @property
    def macros(self) -> Macros:
        total = Macros()
        for meal in self.meals:
            total = total + meal.macros
        return total
