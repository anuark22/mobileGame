extends Node
## Platform-agnostic monetization facade for future AdMob & IAP integration.
##
## In desktop/development builds this safely simulates callbacks so gameplay
## flows can be tested without native Android/iOS plugins attached.

signal rewarded_ad_completed(placement: String, rewarded: bool)
signal purchase_completed(product_id: String, success: bool)

var ads_enabled: bool = false
var iap_enabled: bool = false


func is_monetization_ready() -> bool:
	return ads_enabled or iap_enabled


func show_rewarded_ad(placement: String) -> void:
	if not ads_enabled:
		# Development stub: grant reward safely in local tests without blocking.
		call_deferred("_emit_dev_rewarded_ad", placement)
		return
	# Hook real AdMob plugin call here when targeting release builds.
	call_deferred("_emit_dev_rewarded_ad", placement)


func purchase_product(product_id: String) -> void:
	if not iap_enabled:
		call_deferred("_emit_dev_purchase", product_id, false)
		return
	# Hook real Google Play Billing / StoreKit 2 plugin call here.
	call_deferred("_emit_dev_purchase", product_id, false)


func _emit_dev_rewarded_ad(placement: String) -> void:
	rewarded_ad_completed.emit(placement, true)


func _emit_dev_purchase(product_id: String, success: bool) -> void:
	purchase_completed.emit(product_id, success)
