@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Warranty Claim Item - View'
@Metadata.ignorePropagatedAnnotations: true
define view entity ZR_WarrantyItem
  as select from zwarranty_item
  association to parent ZR_WarrantyClaim as _Claim
    on $projection.ParentUUID = _Claim.ClaimUUID
{
  key item_uuid               as ItemUUID,
      parent_uuid             as ParentUUID,
      item_id                 as ItemID,
      part_number             as PartNumber,
      part_description        as PartDescription,
      @Semantics.quantity.unitOfMeasure: 'QuantityUnit'
      quantity                as Quantity,
      quantity_unit           as QuantityUnit,
      @Semantics.amount.currencyCode: 'CurrencyCode'
      item_amount             as ItemAmount,
      currency_code           as CurrencyCode,
      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      local_last_changed_at   as LocalLastChangedAt,

      _Claim
}
