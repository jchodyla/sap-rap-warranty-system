@EndUserText.label: 'Warranty Claim Item - Consumption View'
@AccessControl.authorizationCheck: #NOT_REQUIRED
@Metadata.allowExtensions: true
define view entity ZC_WarrantyItem
  as projection on ZR_WarrantyItem
{
  key ItemUUID,
      ParentUUID,
      ItemID,
      PartNumber,
      PartDescription,
      Quantity,
      QuantityUnit,
      ItemAmount,
      CurrencyCode,
      LocalLastChangedAt,

      /* Associations */
      _Claim : redirected to parent ZC_WarrantyClaim
}
