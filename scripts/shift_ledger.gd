class_name ShiftLedger
extends RefCounted

const RENT_BDT: int = 1000
# Old auto batteries: a busy day needs a charging stop.
const RANGE_METERS: float = 20000.0
const REWARDED_AD_BDT: int = 200
# Ending a rental away from the garage means the owner sends someone to fetch the vehicle.
const RECOVERY_BASE_BDT: int = 100
const RECOVERY_PER_KM_BDT: int = 40
const CHARGE_BDT_PER_PERCENT: float = 2.0
const CHARGE_PERCENT_PER_SECOND: float = 7.0
var _charge_due: float = 0.0

var active: bool = false
var rent_bdt: int = RENT_BDT
var day: int = 0
var wallet_bdt: int = 0
var fares_bdt: int = 0
var meters_since_charge: float = 0.0
var _reward_ids: Dictionary = {}

func rent(daily_rent: int = RENT_BDT) -> bool:
	if active or daily_rent <= 0:
		return false
	rent_bdt = daily_rent
	active = true
	day += 1
	fares_bdt = 0
	meters_since_charge = 0.0
	return true

func record_distance(meters: float) -> void:
	if active and is_finite(meters) and meters > 0.0:
		meters_since_charge = minf(RANGE_METERS, meters_since_charge + meters)

func remaining_charge() -> float:
	return 1.0 - meters_since_charge / RANGE_METERS

func complete_trip(fare_bdt: int) -> bool:
	if not active or fare_bdt <= 0:
		return false
	fares_bdt += fare_bdt
	return true

# Called only by a future platform adapter after a verified rewarded video callback.
func record_verified_reward(reward_id: String) -> bool:
	if not active or reward_id.is_empty() or _reward_ids.has(reward_id):
		return false
	_reward_ids[reward_id] = true
	fares_bdt += REWARDED_AD_BDT
	return true

func fine(amount: int) -> bool:
	# Comes out of the wallet at once; it may go into debt.
	if not active or amount <= 0:
		return false
	wallet_bdt -= amount
	return true

func recharge() -> void:
	if active:
		meters_since_charge = 0.0

func charge_at_station(delta: float) -> bool:
	# Pay for what goes in. Returns true while current is flowing.
	if not active or not is_finite(delta) or delta <= 0.0 or remaining_charge() >= 1.0:
		return false
	var percent := minf(CHARGE_PERCENT_PER_SECOND*delta,(1.0-remaining_charge())*100.0)
	meters_since_charge = maxf(0.0,meters_since_charge-RANGE_METERS*percent/100.0)
	if meters_since_charge < 0.000001:
		meters_since_charge = 0.0
	_charge_due += percent*CHARGE_BDT_PER_PERCENT
	var whole := floori(_charge_due+0.0000001)
	_charge_due = maxf(0.0,_charge_due-whole)
	wallet_bdt -= whole
	return true

static func repair_cost(condition: float) -> int:
	return ceili((100.0-clampf(condition,0.0,100.0))*3.0) if is_finite(condition) else 0

func repair_vehicle(condition: float) -> int:
	if not active:
		return 0
	var cost := repair_cost(condition)
	wallet_bdt -= cost
	return cost

static func recovery_fee(distance_m: float) -> int:
	return 0 if distance_m <= 0.0 else RECOVERY_BASE_BDT+ceili(distance_m/1000.0)*RECOVERY_PER_KM_BDT

func can_settle() -> bool:
	return active and wallet_bdt + fares_bdt >= rent_bdt

func settle() -> bool:
	if not can_settle():
		return false
	wallet_bdt += fares_bdt - rent_bdt
	fares_bdt = 0
	active = false
	return true


# An abandoned shift still owes the owner the contracted rent; negative wallet is virtual debt.
func settle_early(recovery_bdt: int = 0) -> bool:
	if not active or recovery_bdt < 0:
		return false
	wallet_bdt += fares_bdt-rent_bdt-recovery_bdt
	fares_bdt = 0
	active = false
	return true

func snapshot() -> Dictionary:
	return {"active":active,"rent":rent_bdt,"day":day,"wallet":wallet_bdt,
		"charge_due":_charge_due,"fares":fares_bdt,"meters":meters_since_charge,"reward_ids":_reward_ids.keys()}

func restore(data: Dictionary) -> bool:
	for key in ["rent","day","wallet","fares","meters"]:
		if not data.has(key) or not (data[key] is float or data[key] is int) or not is_finite(float(data[key])):
			return false
	if not data.get("active") is bool or int(data["rent"]) not in [800,900,950,1000] or int(data["day"]) < 0 or int(data["fares"]) < 0 or float(data["meters"]) < 0.0:
		return false
	var reward_ids: Variant = data.get("reward_ids",[])
	if not reward_ids is Array:
		return false
	var restored_rewards: Dictionary = {}
	for id in reward_ids:
		if not id is String or id.is_empty():
			return false
		restored_rewards[id] = true
	var due: Variant = data.get("charge_due",0.0)
	if not (due is float or due is int) or not is_finite(float(due)) or float(due) < 0.0 or float(due) >= 1.0:
		return false
	_charge_due = float(due)
	_reward_ids = restored_rewards
	active = data["active"]
	rent_bdt = int(data["rent"])
	day = int(data["day"])
	wallet_bdt = int(data["wallet"])
	fares_bdt = int(data["fares"])
	meters_since_charge = minf(RANGE_METERS,float(data["meters"]))
	return true
