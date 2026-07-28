CLASS zcl_warranty_data_gen DEFINITION
  PUBLIC FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.

CLASS zcl_warranty_data_gen IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.

    " Clear existing data
    DELETE FROM zwarranty_item.
    DELETE FROM zwarranty_claim.

    MODIFY ENTITIES OF zr_warrantyclaim
      ENTITY Claim
        CREATE FIELDS ( ClaimID VehicleID CustomerName ClaimDate
                        PurchaseDate Description CurrencyCode )
        WITH VALUE #(
          ( %cid         = 'C1'
            ClaimID      = 'WC-000001'
            VehicleID    = 'WBA3A5C55DF123456'
            CustomerName = 'Autohaus Muenchen GmbH'
            ClaimDate    = cl_abap_context_info=>get_system_date( )
            PurchaseDate = '20250115'
            Description  = 'Engine control unit failure'
            CurrencyCode = 'EUR' )
          ( %cid         = 'C2'
            ClaimID      = 'WC-000002'
            VehicleID    = 'WBA7E2C51JG987654'
            CustomerName = 'Fleet Services Wroclaw'
            ClaimDate    = cl_abap_context_info=>get_system_date( )
            PurchaseDate = '20241120'
            Description  = 'Transmission noise under load'
            CurrencyCode = 'EUR' )
          ( %cid         = 'C3'
            ClaimID      = 'WC-000003'
            VehicleID    = 'WBAJA9C58JB246810'
            CustomerName = 'Nordic Motors AS'
            ClaimDate    = cl_abap_context_info=>get_system_date( )
            PurchaseDate = '20230801'
            Description  = 'Infotainment display defect'
            CurrencyCode = 'EUR' ) )

      ENTITY Claim
        CREATE BY \_Item
        FIELDS ( ItemID PartNumber PartDescription Quantity
                 QuantityUnit ItemAmount CurrencyCode )
        WITH VALUE #(
          ( %cid_ref = 'C1'
            %target  = VALUE #(
              ( %cid            = 'I1'
                ItemID          = '0010'
                PartNumber      = '12-31-7-577-651'
                PartDescription = 'Engine control unit'
                Quantity        = 1
                QuantityUnit    = 'ST'
                ItemAmount      = '1250.00'
                CurrencyCode    = 'EUR' )
              ( %cid            = 'I2'
                ItemID          = '0020'
                PartNumber      = '61-13-8-368-085'
                PartDescription = 'Wiring harness'
                Quantity        = 1
                QuantityUnit    = 'ST'
                ItemAmount      = '340.50'
                CurrencyCode    = 'EUR' ) ) )
          ( %cid_ref = 'C2'
            %target  = VALUE #(
              ( %cid            = 'I3'
                ItemID          = '0010'
                PartNumber      = '24-00-7-643-116'
                PartDescription = 'Transmission oil pump'
                Quantity        = 1
                QuantityUnit    = 'ST'
                ItemAmount      = '890.00'
                CurrencyCode    = 'EUR' ) ) )
          ( %cid_ref = 'C3'
            %target  = VALUE #(
              ( %cid            = 'I4'
                ItemID          = '0010'
                PartNumber      = '65-50-9-388-441'
                PartDescription = 'Central display 10.25"'
                Quantity        = 1
                QuantityUnit    = 'ST'
                ItemAmount      = '2100.00'
                CurrencyCode    = 'EUR' ) ) ) )

      MAPPED   DATA(mapped)
      FAILED   DATA(failed)
      REPORTED DATA(reported).

    IF failed IS NOT INITIAL.
      out->write( 'Creation failed:' ).
      out->write( failed ).
      RETURN.
    ENDIF.

    COMMIT ENTITIES RESPONSE OF zr_warrantyclaim
      FAILED   DATA(commit_failed)
      REPORTED DATA(commit_reported).

    IF commit_failed IS NOT INITIAL.
      out->write( 'Commit failed:' ).
      out->write( commit_failed ).
    ELSE.
      out->write( |{ lines( mapped-claim ) } claims created with | &&
                  |{ lines( mapped-item ) } items.| ).
    ENDIF.

  ENDMETHOD.

ENDCLASS.
