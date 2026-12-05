// Set a verified HTTPS app link here after Android and iOS associations are tested.
// Keep this destination independent of checkout URLs and their query parameters.
export const MOBILE_RETURN: Readonly<{ appLink: `https://${string}` | null }> = {
  appLink: null,
};
