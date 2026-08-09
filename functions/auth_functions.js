const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");

// Define secrets
const MSG91_AUTH_KEY = defineSecret("MSG91_AUTH_KEY");
const MSG91_TEMPLATE_ID = defineSecret("MSG91_TEMPLATE_ID");

/**
 * Sends OTP using MSG91
 */
exports.sendOTP = onCall(
  {
    region: "asia-south1",
    secrets: [MSG91_AUTH_KEY, MSG91_TEMPLATE_ID],
  },
  async (request) => {
    const phoneNumber = request.data.phoneNumber;

    if (!phoneNumber) {
      throw new HttpsError("invalid-argument", "Phone number is required.");
    }

    const authKey = MSG91_AUTH_KEY.value();
    const templateId = MSG91_TEMPLATE_ID.value();

    const url = `https://control.msg91.com/api/v5/otp?template_id=${templateId}&mobile=${phoneNumber}&authkey=${authKey}`;

    try {
      const response = await fetch(url, { method: "GET" });
      const result = await response.json();

      if (result.type === "success") {
        return { success: true, message: "OTP sent successfully" };
      } else {
        console.error("MSG91 Error:", result);
        throw new HttpsError("internal", result.message || "Failed to send OTP via MSG91");
      }
    } catch (error) {
      console.error("Error calling MSG91:", error);
      throw new HttpsError("internal", error.message || "An error occurred while sending OTP.");
    }
  }
);

/**
 * Verifies OTP with MSG91 and returns Firebase Custom Token
 */
exports.verifyOTP = onCall(
  {
    region: "asia-south1",
    secrets: [MSG91_AUTH_KEY],
  },
  async (request) => {
    const { phoneNumber, otp } = request.data;

    if (!phoneNumber || !otp) {
      throw new HttpsError("invalid-argument", "Phone number and OTP are required.");
    }

    const authKey = MSG91_AUTH_KEY.value();
    const url = `https://control.msg91.com/api/v5/otp/verify?otp=${otp}&mobile=${phoneNumber}&authkey=${authKey}`;

    try {
      const response = await fetch(url, { method: "GET" });
      const result = await response.json();

      if (result.type === "success") {
        // OTP Verified! Now handle Firebase Auth
        let userRecord;
        try {
          // Check if user exists by phone number
          userRecord = await admin.auth().getUserByPhoneNumber(phoneNumber);
        } catch (error) {
          if (error.code === "auth/user-not-found") {
            // Create new user if not found
            userRecord = await admin.auth().createUser({
              phoneNumber: phoneNumber,
            });
          } else {
            throw error;
          }
        }

        // Generate Custom Token
        const customToken = await admin.auth().createCustomToken(userRecord.uid);
        return { success: true, token: customToken };
      } else {
        console.error("MSG91 Verification Error:", result);
        throw new HttpsError("permission-denied", result.message || "Invalid OTP");
      }
    } catch (error) {
      console.error("Error verifying OTP:", error);
      if (error instanceof HttpsError) throw error;
      throw new HttpsError("internal", error.message || "An error occurred during verification.");
    }
  }
);
