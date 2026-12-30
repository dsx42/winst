#Requires -Version 5.1

function New-WinstDownloadBatch {
    # 只由最外层操作持有。按准备顺序枚举会话，避免在清单或下载记录上附加临时地址。
    return @{
        PasteIds = New-WinstOrdinalDictionary
        PreparedTools = New-WinstOrdinalDictionary
        Sessions = New-WinstOrdinalDictionary
        RetryIds = New-WinstOrdinalDictionary
        Deferred = New-WinstOrdinalDictionary
        Published = New-WinstOrdinalDictionary
        ChecksumFailures = New-WinstOrdinalDictionary
        Started = $false
    }
}
