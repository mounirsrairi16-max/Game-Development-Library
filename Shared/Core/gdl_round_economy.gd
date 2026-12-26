class_name GdlRoundEconomy
extends RefCounted
## In-match wallet for round-based modes, data driven (one instance per squad).
##
## Squads start with the same funds, a round win pays a fixed reward, a loss
## pays a base reward that grows with the loss streak, and an objective bonus
## (plant / defuse) can be added. Funds are capped. The wallet is independent
## from any long-term progression profile.
## A common preset is: start 800, cap 9000, win 3000, loss 1900 + 500 per
## streak step (max streak 4), objective bonus 300, full-buy at 4400, eco below 2000.
##
##   var eco := GdlRoundEconomy.new()
##   eco.configure({"starting_funds": 800, "maximum_funds": 9000, "win_reward": 3000, ...})
##   eco.record_round(false, false)   # lost round, no objective -> 1900
##   eco.spend(2200)

var starting_funds: int = 0
var maximum_funds: int = 0
var win_reward: int = 0
var loss_base_reward: int = 0
var loss_streak_bonus: int = 0
var maximum_loss_streak: int = 1
var objective_bonus: int = 0
var buy_cap: int = 0
var eco_threshold: int = 0

var funds: int = 0
var loss_streak: int = 0


func configure(cfg: Dictionary) -> void:
	starting_funds = maxi(0, int(cfg.get("starting_funds", 0)))
	maximum_funds = maxi(starting_funds, int(cfg.get("maximum_funds", starting_funds)))
	win_reward = maxi(0, int(cfg.get("win_reward", 0)))
	loss_base_reward = maxi(0, int(cfg.get("loss_base_reward", 0)))
	loss_streak_bonus = maxi(0, int(cfg.get("loss_streak_bonus", 0)))
	maximum_loss_streak = maxi(1, int(cfg.get("maximum_loss_streak", 1)))
	objective_bonus = maxi(0, int(cfg.get("objective_bonus", 0)))
	buy_cap = maxi(0, int(cfg.get("buy_cap", 0)))
	eco_threshold = maxi(0, int(cfg.get("eco_threshold", 0)))
	reset()


func reset() -> void:
	funds = starting_funds
	loss_streak = 0


## Pay the reward of one finished round. Returns the reward that was added.
func record_round(won: bool, objective_completed: bool = false) -> int:
	if won:
		loss_streak = 0
		funds = mini(funds + win_reward, maximum_funds)
		return win_reward
	loss_streak = mini(loss_streak + 1, maximum_loss_streak)
	var reward: int = loss_base_reward + mini(loss_streak - 1, maximum_loss_streak - 1) * loss_streak_bonus
	if objective_completed:
		reward += objective_bonus
	funds = mini(funds + reward, maximum_funds)
	return reward


## Spend up to the available funds. Returns the amount really spent.
func spend(amount: int) -> int:
	var spent: int = clampi(amount, 0, funds)
	funds -= spent
	return spent


## Halftime: exchange wallets with the other squad's economy instance.
func swap_with(other: GdlRoundEconomy) -> void:
	if other == null:
		return
	var f: int = funds
	funds = other.funds
	other.funds = f
	var s: int = loss_streak
	loss_streak = other.loss_streak
	other.loss_streak = s


func apply_network_funds(p_funds: int) -> void:
	funds = clampi(p_funds, 0, maximum_funds)


func can_full_buy() -> bool:
	return funds >= buy_cap


func should_eco() -> bool:
	return funds < eco_threshold
