@EndUserText.label: 'Warranty Claim - Consumption View'
@AccessControl.authorizationCheck: #NOT_REQUIRED
@Metadata.allowExtensions: true
define root view entity ZC_WarrantyClaim
  provider contract transactional_query
  as projection on ZR_WarrantyClaim
{
  key ClaimUUID,
      ClaimID,
      VehicleID,
      CustomerName,
      ClaimDate,
      PurchaseDate,
      Description,
      TotalAmount,
      CurrencyCode,
      OverallStatus,
      CreatedBy,
      CreatedAt,
      LastChangedBy,
      LastChangedAt,
      LocalLastChangedAt,

      /* Associations */
      _Item : redirected to composition child ZC_WarrantyItem
}
