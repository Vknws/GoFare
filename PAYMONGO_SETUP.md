# PayMongo Integration Setup Guide

This guide explains how to set up PayMongo payment integration for the Go Fare application.

## Prerequisites

1. Create a PayMongo account at [https://dashboard.paymongo.com/](https://dashboard.paymongo.com/)
2. Complete the account verification process
3. Get your API keys from the dashboard

## Configuration

### 1. Environment Variables

Add the following variables to your `.env` file:

```env
# PayMongo Configuration
PAYMONGO_SECRET_KEY=sk_test_your_secret_key_here
PAYMONGO_PUBLIC_KEY=pk_test_your_public_key_here
```

### 2. API Keys

- **Secret Key**: Used for server-side operations (creating payment intents, processing payments)
- **Public Key**: Used for client-side operations (creating payment methods)

### 3. Testing vs Production

- **Testing**: Use keys that start with `sk_test_` and `pk_test_`
- **Production**: Use keys that start with `sk_live_` and `pk_live_`

## Payment Flow

The integration follows PayMongo's Payment Intent workflow:

1. **Create Payment Intent**: Server creates a payment intent with the amount and metadata
2. **Create Payment Method**: Client creates a GCash payment method
3. **Attach Payment Method**: Server attaches the payment method to the payment intent
4. **Process Payment**: PayMongo handles the payment processing
5. **Handle Result**: Application handles success/failure responses

## Supported Payment Methods

Currently implemented:
- **GCash**: Mobile wallet payments

Can be extended to support:
- Credit/Debit Cards
- Online Banking (BPI, UBP)
- Other e-wallets

## Security Notes

- Never expose your secret key in client-side code
- Always use HTTPS in production
- Validate webhook signatures for production use
- Store sensitive data securely

## Testing

Use PayMongo's test cards and test accounts for development:

- Test GCash: Use PayMongo's test GCash account
- Test Cards: Use PayMongo's test card numbers
- Test Amounts: Use small amounts for testing

## Common Issues

### Payment Method Allowed Error
If you encounter the error "payment_method_allowed is required", this has been fixed in the implementation. The PayMongo service now automatically includes `['gcash']` in the `payment_method_allowed` field when creating payment intents.

### Return URL Required Error
If you encounter the error "return_url is requested for payment method gcash", this has been fixed in the implementation. The PayMongo service now automatically includes the return URL when attaching payment methods for GCash payments.

### URL Launch Loop Issue
If the PayMongo payment URL keeps launching in a loop, this has been fixed in the implementation. The status checking now only monitors payment status without creating new payment flows, preventing the infinite loop issue.

### Automatic Wallet Reload
When payment is successfully completed, the application automatically:
1. Reloads the user's wallet with the payment amount
2. Adds a transaction record to the spending history
3. Updates the balance display in real-time
4. Shows detailed success notifications to the user
5. Provides refresh functionality for balance and transaction history

### Enhanced User Experience
- **Balance Card**: Shows refresh button and manual refresh option
- **Spending History**: Auto-refreshes when page becomes visible, shows floating refresh button
- **Transaction Display**: Enhanced reload transactions with "Card Reload via PayMongo" label
- **Success Notifications**: Detailed notifications showing payment amount, new balance, and transaction recording
- **Real-time Updates**: Balance and transaction history update automatically after successful payment

### Redirect URL Handling
When a payment requires user interaction (like GCash), PayMongo returns a `next_action` with a redirect URL and return URL. The app will:
1. Automatically attempt to open the payment URL in the user's browser
2. Show an "Open Payment" button if the automatic redirect fails
3. Display the return URL where users will be redirected after payment completion
4. Automatically poll for payment status every 3 seconds after opening the payment URL
5. Update the payment status in real-time when the user completes payment

### Return URL Flow
Based on your PayMongo configuration, the return URL is:
```
https://dashboard.paymongo.com/bridge?payment_intent_id=pi_JfiVPDbbou9nKWXoGFKe5raz
```

This URL is where PayMongo redirects users after payment completion. The app monitors this flow and automatically detects when payment is successful or failed.

## Webhooks (Optional)

For production, consider implementing webhooks to handle payment status updates:

1. Create webhook endpoints in your application
2. Register webhook URLs in PayMongo dashboard
3. Handle payment status changes automatically

## Documentation

- [PayMongo API Documentation](https://developers.paymongo.com/docs/introduction)
- [Payment Intent Workflow](https://developers.paymongo.com/docs/payment-intent-workflow)
- [GCash Integration](https://developers.paymongo.com/docs/payment-channels)

## Support

For PayMongo-specific issues:
- [PayMongo Support](https://developers.paymongo.com/docs/introduction#feedback-and-support)
- [PayMongo Dashboard](https://dashboard.paymongo.com/)

For Go Fare integration issues:
- Check the application logs
- Verify environment variables
- Test with PayMongo's test environment first


## Payment Intent Paymongo
{
  "data": {
    "id": "pi_JfiVPDbbou9nKWXoGFKe5raz",
    "type": "payment_intent",
    "attributes": {
      "amount": 2000,
      "capture_type": "automatic",
      "client_key": "pi_JfiVPDbbou9nKWXoGFKe5raz_client_z3Bz8CEfTNFBjzw3hYKg8FJC",
      "currency": "PHP",
      "description": "Test@payment",
      "livemode": false,
      "original_amount": 2000,
      "statement_descriptor": "Arvin Ian Alajor",
      "status": "awaiting_payment_method",
      "last_payment_error": null,
      "payment_method_allowed": [
        "gcash"
      ],
      "payments": [],
      "next_action": null,
      "payment_method_options": null,
      "metadata": null,
      "setup_future_usage": null,
      "created_at": 1760786136,
      "updated_at": 1760786136
    }
  }
}

## Create a Payment Method PayMongo
{
  "data": {
    "id": "pm_KHAamjbDakjF4yCFu4DM2uV3",
    "type": "payment_method",
    "attributes": {
      "livemode": false,
      "type": "gcash",
      "billing": null,
      "created_at": 1760785607,
      "updated_at": 1760785607,
      "details": null,
      "metadata": null
    }
  }
}
## Attach to payment intent
{
  "data": {
    "id": "pi_JfiVPDbbou9nKWXoGFKe5raz",
    "type": "payment_intent",
    "attributes": {
      "amount": 2000,
      "capture_type": "automatic",
      "client_key": "pi_JfiVPDbbou9nKWXoGFKe5raz_client_z3Bz8CEfTNFBjzw3hYKg8FJC",
      "currency": "PHP",
      "description": "Test@payment",
      "livemode": false,
      "original_amount": 2000,
      "statement_descriptor": "Arvin Ian Alajor",
      "status": "awaiting_next_action",
      "last_payment_error": null,
      "payment_method_allowed": [
        "gcash"
      ],
      "payments": [],
      "next_action": {
        "type": "redirect",
        "redirect": {
          "url": "https://secure-authentication.paymongo.com/sources?id=src_bs1uHtm32j6BsYFR8a2YTsSm",
          "return_url": "https://dashboard.paymongo.com/bridge?payment_intent_id=pi_JfiVPDbbou9nKWXoGFKe5raz"
        }
      },
      "payment_method_options": null,
      "metadata": null,
      "setup_future_usage": null,
      "created_at": 1760786136,
      "updated_at": 1760786435
    }
  }
}