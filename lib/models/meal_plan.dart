import 'recipe.dart';

class MealPlanEntry {
  const MealPlanEntry({required this.mealType, required this.recipe});

  final String mealType;
  final Recipe recipe;
}
