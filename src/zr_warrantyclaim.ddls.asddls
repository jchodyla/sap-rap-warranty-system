@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Warranty Claim - Root View'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZR_WarrantyClaim
  as select from zwarranty_claim
  composition [0..*] of ZR_WarrantyItem as _Item
{
  key claim_uuid              as ClaimUUID,
      claim_id                as ClaimID,
      vehicle_id              as VehicleID,
      customer_name           as CustomerName,
      claim_date              as ClaimDate,
      purchase_date           as PurchaseDate,
      description             as Description,
      @Semantics.amount.currencyCode: 'CurrencyCode'
      total_amount            as TotalAmount,
      currency_code           as CurrencyCode,
      overall_status          as OverallStatus,
      @Semantics.user.createdBy: true
      created_by              as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at              as CreatedAt,
      @Semantics.user.lastChangedBy: true
      last_changed_by         as LastChangedBy,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at         as LastChangedAt,
      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      local_last_changed_at   as LocalLastChangedAt,

      _Item
}
