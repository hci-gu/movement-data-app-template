package study

import "regexp"

var verifiedIdentityFormat = regexp.MustCompile(`^[0-9]{12}$`)

// base contains YYYYMMDD and the three-digit individual number.
func personalCheckDigit(base string) int {
	sum := 0
	for i, ch := range base[2:] {
		n := int(ch - '0')
		if i%2 == 0 {
			n *= 2
		}
		sum += n/10 + n%10
	}
	return (10 - sum%10) % 10
}

// Gender reads the registered category from an already verified Swedish identity.
// Missing or malformed identities never acquire a gender-specific audience.
func Gender(personalNumber string) string {
	if !verifiedIdentityFormat.MatchString(personalNumber) {
		return "unknown"
	}
	if (personalNumber[10]-'0')%2 == 0 {
		return "female"
	}
	return "male"
}
