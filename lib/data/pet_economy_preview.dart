/// Enables the planned economy in internal builds before the server rollout.
const previewPetEconomy = bool.fromEnvironment('NAVIPET_ECONOMY_PREVIEW');

const plannedPackPrices = {1: 50, 5: 200, 10: 400};
const plannedDailyTaskReward = 5;

String dailyTaskRewardLabel(int liveAmount, {required bool received}) =>
    previewPetEconomy && !received
    ? '+$plannedDailyTaskReward planned'
    : '+$liveAmount';
