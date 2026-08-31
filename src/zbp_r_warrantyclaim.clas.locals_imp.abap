CLASS lhc_item DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS calculateTotalAmount FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Item~calculateTotalAmount.
    METHODS validateAmount FOR VALIDATE ON SAVE
      IMPORTING keys FOR Item~validateAmount.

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

  METHOD validateAmount.
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Item
        FIELDS ( ItemAmount Quantity PartNumber )
        WITH CORRESPONDING #( keys )
      RESULT DATA(items).

    LOOP AT items INTO DATA(item).

      IF item-ItemAmount <= 0.
        APPEND VALUE #( %tky = item-%tky ) TO failed-item.
        APPEND VALUE #( %tky = item-%tky
                        %state_area = 'VALIDATE_AMOUNT'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Item amount must be greater than zero' )
                        %element-ItemAmount = if_abap_behv=>mk-on )
          TO reported-item.
      ENDIF.

      IF item-Quantity <= 0.
        APPEND VALUE #( %tky = item-%tky ) TO failed-item.
        APPEND VALUE #( %tky = item-%tky
                        %state_area = 'VALIDATE_AMOUNT'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Quantity must be greater than zero' )
                        %element-Quantity = if_abap_behv=>mk-on )
          TO reported-item.
      ENDIF.

    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

CLASS lhc_Claim DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.

    METHODS get_instance_authorizations FOR INSTANCE AUTHORIZATION
      IMPORTING keys REQUEST requested_authorizations FOR Claim RESULT result.
    METHODS setinitialstatus FOR DETERMINE ON MODIFY
      IMPORTING keys FOR claim~setinitialstatus.
    METHODS validatedates FOR VALIDATE ON SAVE
      IMPORTING keys FOR claim~validatedates.
    METHODS validatecustomer FOR VALIDATE ON SAVE
      IMPORTING keys FOR claim~validatecustomer.
    METHODS submitclaim FOR MODIFY
      keys FOR ACTION claim~submitclaim RESULT result.
    METHODS approveclaim FOR MODIFY
      keys FOR ACTION claim~approveclaim RESULT result.
    METHODS rejectclaim FOR MODIFY
      keys FOR ACTION claim~rejectclaim RESULT result.
    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR Claim RESULT result.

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

  METHOD validateDates.
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        FIELDS ( ClaimID ClaimDate PurchaseDate )
        WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    LOOP AT claims INTO DATA(claim).

      APPEND VALUE #( %tky = claim-%tky ) TO failed-claim.

      IF claim-ClaimDate IS INITIAL.
        APPEND VALUE #( %tky = claim-%tky
                        %state_area = 'VALIDATE_DATES'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Claim date must be entered' )
                        %element-ClaimDate = if_abap_behv=>mk-on )
          TO reported-claim.
        CONTINUE.
      ENDIF.

      IF claim-PurchaseDate IS NOT INITIAL AND
         claim-ClaimDate < claim-PurchaseDate.
        APPEND VALUE #( %tky = claim-%tky
                        %state_area = 'VALIDATE_DATES'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Claim date cannot be before purchase date' )
                        %element-ClaimDate = if_abap_behv=>mk-on )
          TO reported-claim.
        CONTINUE.
      ENDIF.

      " Warranty period: 2 years from purchase
      IF claim-PurchaseDate IS NOT INITIAL AND
         claim-ClaimDate > cl_abap_context_info=>get_system_date( ).
        APPEND VALUE #( %tky = claim-%tky
                        %state_area = 'VALIDATE_DATES'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Claim date cannot be in the future' )
                        %element-ClaimDate = if_abap_behv=>mk-on )
          TO reported-claim.
        CONTINUE.
      ENDIF.

      " Valid: remove from failed
      DELETE failed-claim WHERE %tky = claim-%tky.

    ENDLOOP.
  ENDMETHOD.

  METHOD validateCustomer.
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        FIELDS ( CustomerName )
        WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    LOOP AT claims INTO DATA(claim).
      IF claim-CustomerName IS INITIAL.
        APPEND VALUE #( %tky = claim-%tky ) TO failed-claim.
        APPEND VALUE #( %tky = claim-%tky
                        %state_area = 'VALIDATE_CUSTOMER'
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-error
                                 text     = 'Customer name is required' )
                        %element-CustomerName = if_abap_behv=>mk-on )
          TO reported-claim.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

    METHOD submitClaim.
    MODIFY ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        UPDATE FIELDS ( OverallStatus )
        WITH VALUE #( FOR key IN keys
                      ( %tky          = key-%tky
                        OverallStatus = 'S' ) ).

    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    result = VALUE #( FOR claim IN claims
                      ( %tky   = claim-%tky
                        %param = claim ) ).

    LOOP AT claims INTO DATA(c).
      APPEND VALUE #( %tky = c-%tky
                      %msg = new_message_with_text(
                               severity = if_abap_behv_message=>severity-success
                               text     = 'Claim submitted for approval' ) )
        TO reported-claim.
    ENDLOOP.
  ENDMETHOD.


  METHOD approveClaim.
    MODIFY ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        UPDATE FIELDS ( OverallStatus )
        WITH VALUE #( FOR key IN keys
                      ( %tky          = key-%tky
                        OverallStatus = 'A' ) ).

    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    result = VALUE #( FOR claim IN claims
                      ( %tky   = claim-%tky
                        %param = claim ) ).

    LOOP AT claims INTO DATA(c).
      APPEND VALUE #( %tky = c-%tky
                      %msg = new_message_with_text(
                               severity = if_abap_behv_message=>severity-success
                               text     = 'Claim approved' ) )
        TO reported-claim.
    ENDLOOP.
  ENDMETHOD.


  METHOD rejectClaim.
    MODIFY ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        UPDATE FIELDS ( OverallStatus )
        WITH VALUE #( FOR key IN keys
                      ( %tky          = key-%tky
                        OverallStatus = 'R' ) ).

    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        ALL FIELDS WITH CORRESPONDING #( keys )
      RESULT DATA(claims).

    result = VALUE #( FOR claim IN claims
                      ( %tky   = claim-%tky
                        %param = claim ) ).

    LOOP AT claims INTO DATA(c).
      APPEND VALUE #( %tky = c-%tky
                      %msg = new_message_with_text(
                               severity = if_abap_behv_message=>severity-warning
                               text     = 'Claim rejected' ) )
        TO reported-claim.
    ENDLOOP.
  ENDMETHOD.


  METHOD get_instance_features.
    READ ENTITIES OF zr_warrantyclaim IN LOCAL MODE
      ENTITY Claim
        FIELDS ( OverallStatus )
        WITH CORRESPONDING #( keys )
      RESULT DATA(claims)
      FAILED failed.

    result = VALUE #( FOR claim IN claims
                      ( %tky = claim-%tky

                        %action-submitClaim =
                          COND #( WHEN claim-OverallStatus = 'N'
                                  THEN if_abap_behv=>fc-o-enabled
                                  ELSE if_abap_behv=>fc-o-disabled )

                        %action-approveClaim =
                          COND #( WHEN claim-OverallStatus = 'S'
                                  THEN if_abap_behv=>fc-o-enabled
                                  ELSE if_abap_behv=>fc-o-disabled )

                        %action-rejectClaim =
                          COND #( WHEN claim-OverallStatus = 'S'
                                  THEN if_abap_behv=>fc-o-enabled
                                  ELSE if_abap_behv=>fc-o-disabled ) ) ).
  ENDMETHOD.

ENDCLASS.
