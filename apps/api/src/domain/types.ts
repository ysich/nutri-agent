export type MealSlot = "breakfast" | "lunch" | "dinner" | "snack";

export interface Nutrients {
  kcal: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  fiberG: number;
}

export interface UserProfile {
  targetKcal: number;
  goal: "lose" | "maintain" | "gain";
  allergies: string[];
  dislikes: string[];
  diet?: string;
}

export interface UserMemory {
  preferences: string[];
  avoidances: string[];
  notes: string[];
}

export interface PantryItem {
  id: string;
  name: string;
  amount: number;
  unit: string;
  gramsAvailable?: number;
  expiresOn?: string;
  nutritionPer100g?: Partial<Nutrients>;
}

export interface FoodDefinition {
  id: string;
  name: string;
  aliases: string[];
  category: "protein" | "carb" | "vegetable" | "fruit" | "dairy" | "fat" | "other";
  nutrientsPer100g: Nutrients;
  pantryItemId?: string;
  gramsAvailable?: number;
}

export interface PlannedFood {
  id: string;
  foodId: string;
  name: string;
  amountGrams: number;
  nutrients: Nutrients;
  pantryItemId?: string;
  reason?: string;
}

export interface PlannedMeal {
  id: string;
  slot: MealSlot;
  title: string;
  items: PlannedFood[];
  nutrients: Nutrients;
}

export interface DailyPlan {
  id: string;
  date: string;
  targetKcal: number;
  meals: PlannedMeal[];
  nutrients: Nutrients;
  rationale: string;
  warnings: string[];
}

export interface ActualIntake {
  id: string;
  slot: MealSlot;
  name: string;
  foodId?: string;
  plannedItemId?: string;
  nutrients: Nutrients;
  recordedAt: string;
}

export interface PlanRequest {
  date: string;
  profile: UserProfile;
  pantry: PantryItem[];
  memory?: UserMemory;
  recentSummary?: string;
}

export interface ReviewRequest {
  plan: DailyPlan;
  actual: ActualIntake[];
  memory?: UserMemory;
}

export interface DailyReview {
  adherenceRate: number;
  planned: Nutrients;
  actual: Nutrients;
  delta: Nutrients;
  completed: PlannedFood[];
  missed: PlannedFood[];
  extras: ActualIntake[];
  summary: string;
  wins: string[];
  adjustments: string[];
}

export interface ChatRequest {
  message: string;
  history?: Array<{ role: "user" | "assistant"; content: string }>;
  context: {
    profile: UserProfile;
    pantry: PantryItem[];
    plan?: DailyPlan;
    actual?: ActualIntake[];
    memory?: UserMemory;
  };
}

export interface MemoryProposal {
  kind: "preference" | "avoidance" | "allergy" | "goal" | "note";
  value: string;
  reason: string;
}

export interface NutritionLabel {
  productName?: string;
  basis: "per100g" | "perServing";
  servingSizeG?: number;
  energyKj?: number;
  nutrients: Nutrients;
  confidence: number;
  rawText?: string;
  warnings: string[];
}

export interface LabelRequest {
  imageBase64: string;
  mimeType: "image/jpeg" | "image/png" | "image/webp";
}

export interface AgentPlanDraft {
  meals: Array<{
    slot: MealSlot;
    title: string;
    items: Array<{ foodId: string; amountGrams: number; reason?: string }>;
  }>;
  rationale: string;
  warnings?: string[];
}

export interface AgentReviewDraft {
  summary: string;
  wins: string[];
  adjustments: string[];
}

