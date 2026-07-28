CLASS lhc_item DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS calculateTotalAmount FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Item~calculateTotalAmount.

ENDCLASS.

CLASS lhc_item IMPLEMENTATION.

  METHOD calculateTotalAmount.
    " Get the parent claims of the changed items
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Item BY \_Claim
        FIELDS ( ClaimUUID )
        WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    SORT claims BY ClaimUUID.
    DELETE ADJACENT DUPLICATES FROM claims COMPARING ClaimUUID.

    DATA claims_update TYPE TABLE FOR UPDATE zr_warrantyclaim.

    LOOP AT claims INTO DATA(claim).

      " Read all items belonging to this claim
      READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
        ENTITY Claim BY \_Item
          FIELDS ( ItemAmount CurrencyCode )
          WITH VALUE #( ( %tky = claim-%tky ) )
        RESULT DATA(items).

      DATA total    TYPE zwarranty_claim-total_amount.
      DATA currency TYPE zwarranty_claim-currency_code.
      CLEAR: total, currency.

      LOOP AT items INTO DATA(item).
        total += item-ItemAmount.
        IF currency IS INITIAL.
          currency = item-CurrencyCode.
        ENDIF.
      ENDLOOP.

      APPEND VALUE #( %tky         = claim-%tky
                      TotalAmount  = total
                      CurrencyCode = COND #( WHEN currency IS NOT INITIAL
                                             THEN currency
                                             ELSE 'EUR' ) )
        TO claims_update.

    ENDLOOP.

    MODIFY ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        UPDATE FIELDS ( TotalAmount CurrencyCode )
        WITH claims_update
      REPORTED DATA(update_reported).

    reported = CORRESPONDING #( DEEP update_reported ).
  ENDMETHOD.

ENDCLASS.

CLASS lhc_Claim DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.

    METHODS get_instance_authorizations FOR INSTANCE AUTHORIZATION
      IMPORTING keys REQUEST requested_authorizations FOR Claim RESULT result.
    METHODS setinitialstatus FOR DETERMINE ON MODIFY
      IMPORTING keys FOR claim~setinitialstatus.

ENDCLASS.

CLASS lhc_Claim IMPLEMENTATION.

  METHOD get_instance_authorizations.
  ENDMETHOD.

  METHOD setInitialStatus.
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        FIELDS ( OverallStatus )
        WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    DELETE claims WHERE OverallStatus IS NOT INITIAL.
    CHECK claims IS NOT INITIAL.

    MODIFY ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        UPDATE FIELDS ( OverallStatus )
        WITH VALUE #( FOR claim IN claims (
                        %tky          = claim-%tky
                        OverallStatus = 'N' ) )
      REPORTED DATA(update_reported).

    reported = CORRESPONDING #( DEEP update_reported ).
  ENDMETHOD.

ENDCLASS.
