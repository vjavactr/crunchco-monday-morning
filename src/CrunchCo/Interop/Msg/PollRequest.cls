/// Ask for the current and forecast humidity at a location.
Class CrunchCo.Interop.Msg.PollRequest Extends Ens.Request
{

Property LocationId As %String(MAXLEN = 64);

Property Latitude As %String(MAXLEN = 20);

Property Longitude As %String(MAXLEN = 20);

}
